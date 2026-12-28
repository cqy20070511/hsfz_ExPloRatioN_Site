#!/usr/bin/env python3
"""Generals.io 32x32 8-player FFA v2 Trainer (RTX 5090 32 GiB).
- 3-level U-Net (48/96/128) + 8x8 4-head Transformer (~1.73M policy, ~3.3 MiB GNET v2 FP16)
- Training-only Asymmetric Privileged Critic
- Persistent 32-ch fair Fog-of-War memory + permutation-invariant enemy leaderboard features
- Compressed snapshot rollout buffer (on-the-fly GPU re-encoding, ~2.5 GiB vs 32+ GiB)
- Anti-reward-hacking pure-win + relative bounded PBRS (gamma=0.997, terminated vs truncated)
- 4-stage curriculum: BC (5%) -> Close-Spawn (15%) -> Mixed Self-Play (50%) -> Strong History (30%)
- EMA (0.99/rollout) + independent rotated eval (Current & EMA) + atomic checkpointing
"""

import argparse
import copy
import math
import os
import signal
import sys
import time

import torch
import torch.nn.functional as F

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from env_gpu import (
    GeneralsGPUEnv,
    H,
    W,
    N_CELLS,
    N_FACTIONS,
    N_ACTIONS,
    MAX_STEPS,
    OBS_CHANNELS,
    CRITIC_CHANNELS,
    heuristic_policy_gpu,
)
from model import GeneralsUNetV2, count_policy_params, export_fp16_bin


def get_ram_and_page_cache():
    rss_mib = 0.0
    try:
        with open("/proc/self/status", "r", encoding="utf-8") as f:
            for line in f:
                if line.startswith("VmRSS:"):
                    rss_mib = int(line.split()[1]) / 1024.0
                    break
    except OSError:
        pass
    cached_gib = 0.0
    try:
        with open("/proc/meminfo", "r", encoding="utf-8") as f:
            for line in f:
                if line.startswith("Cached:"):
                    cached_gib = int(line.split()[1]) / (1024.0 * 1024.0)
                    break
    except OSError:
        pass
    return rss_mib, cached_gib


def atomic_torch_save(obj, path: str) -> None:
    d = os.path.dirname(path) or "."
    os.makedirs(d, exist_ok=True)
    tmp = path + ".tmp"
    torch.save(obj, tmp)
    os.replace(tmp, path)


def atomic_export_fp16(model: GeneralsUNetV2, out_path: str) -> int:
    d = os.path.dirname(out_path) or "."
    os.makedirs(d, exist_ok=True)
    tmp = out_path + ".tmp"
    sz = export_fp16_bin(model, tmp)
    os.replace(tmp, out_path)
    return sz


def masked_sample(logits: torch.Tensor, valid_mask: torch.Tensor, temperature: float = 1.0):
    masked = logits.float().masked_fill(~valid_mask, -1e9)
    if temperature != 1.0:
        masked = masked / max(temperature, 1e-4)
    log_probs = F.log_softmax(masked, dim=-1)
    probs = log_probs.exp()
    action = torch.multinomial(probs, 1).squeeze(-1)
    chosen_lp = log_probs.gather(1, action.unsqueeze(-1)).squeeze(-1)
    return action, chosen_lp


def load_snapshot_into(dst: GeneralsUNetV2, src: GeneralsUNetV2) -> None:
    with torch.no_grad():
        for pd, ps in zip(dst.parameters(), src.parameters()):
            pd.copy_(ps)
        for bd, bs in zip(dst.buffers(), src.buffers()):
            bd.copy_(bs)


def pack_state_dict_cpu_fp16(model: GeneralsUNetV2):
    out = {}
    for k, v in model.state_dict().items():
        if v.is_floating_point():
            out[k] = v.detach().to(device="cpu", dtype=torch.float16)
        else:
            out[k] = v.detach().to(device="cpu").clone()
    return out


def load_cpu_fp16_state_dict(dst: GeneralsUNetV2, sd_cpu, device: torch.device) -> None:
    dst_sd = dst.state_dict()
    mapped = {}
    for k, v in sd_cpu.items():
        if k in dst_sd and v.is_floating_point():
            mapped[k] = v.to(device=device, dtype=dst_sd[k].dtype)
        else:
            mapped[k] = v.to(device=device)
    dst.load_state_dict(mapped)


def set_ppo_train_mode(model: GeneralsUNetV2) -> None:
    model.train()
    for m in model.modules():
        if isinstance(m, torch.nn.BatchNorm2d):
            m.eval()


@torch.no_grad()
def update_ema(ema_model: GeneralsUNetV2, raw_model: GeneralsUNetV2, decay: float = 0.99) -> None:
    for pe, pr in zip(ema_model.parameters(), raw_model.parameters()):
        pe.mul_(decay).add_(pr, alpha=1.0 - decay)
    for be, br in zip(ema_model.buffers(), raw_model.buffers()):
        be.copy_(br)


@torch.no_grad()
def eval_rotated_games(
    cand_model: GeneralsUNetV2,
    eval_env: GeneralsGPUEnv,
    n_games: int,
    opp_mode: str = "heuristic",
    opp_model: GeneralsUNetV2 = None,
    temperature: float = 0.25,
):
    """Single-seat replacement rotated evaluation on disjoint eval_env."""
    was_c = cand_model.training
    cand_model.eval()
    if opp_model is not None:
        was_o = opp_model.training
        opp_model.eval()
    else:
        was_o = False

    B = eval_env.B
    waves = max(1, (n_games + B - 1) // B)
    win_sum = 0.0
    lead_sum = 0.0
    trunc_sum = 0.0
    rank_sum = 0.0
    kill_sum = 0.0
    city_sum = 0.0
    len_sum = 0.0
    done_cnt = 0

    for w_idx in range(waves):
        seat_c = w_idx % N_FACTIONS
        map_off = (w_idx // N_FACTIONS) * B
        eval_env.reset_all(deterministic_offset=map_off, seat_rotate=seat_c)
        finished = torch.zeros((B,), dtype=torch.bool, device=eval_env.device)

        for _ in range(MAX_STEPS):
            actions = torch.empty((B, N_FACTIONS), dtype=torch.int64, device=eval_env.device)
            ob_c, _, vm_c = eval_env.encode_obs(seat_c, out_dtype=torch.bfloat16, need_priv=False)
            with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                lg_c, _ = cand_model(ob_c, None)
            act_c, _ = masked_sample(lg_c, vm_c, temperature=temperature)
            actions[:, seat_c] = act_c

            if opp_mode == "heuristic" or opp_model is None:
                for p in range(N_FACTIONS):
                    if p == seat_c:
                        continue
                    actions[:, p] = heuristic_policy_gpu(eval_env, p, noise_scale=1.2 if (p % 2 == 0) else 2.0, style=p % 4)
            else:
                opp_seats = [p for p in range(N_FACTIONS) if p != seat_c]
                ob_list, vm_list = [], []
                for p in opp_seats:
                    ob_p, _, vm_p = eval_env.encode_obs(p, out_dtype=torch.bfloat16, need_priv=False)
                    ob_list.append(ob_p)
                    vm_list.append(vm_p)
                with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                    lg_o, _ = opp_model(torch.cat(ob_list, dim=0), None)
                act_o, _ = masked_sample(lg_o, torch.cat(vm_list, dim=0), temperature=temperature)
                act_o = act_o.view(N_FACTIONS - 1, B)
                for idx_o, p in enumerate(opp_seats):
                    actions[:, p] = act_o[idx_o]

            ev = eval_env.step(actions)
            active = (~finished).float()
            kill_sum += float((ev["kills"][:, seat_c] * active).sum().item())
            city_sum += float((ev["city_caps"][:, seat_c] * active).sum().item())
            c_dead = ~eval_env.alive[:, seat_c]
            nd = (ev["done"] | c_dead) & (~finished)
            if nd.any():
                win_sum += float(ev["won"][nd, seat_c].float().sum().item())
                final_r = torch.where(ev["done"][nd], ev["ranks"][nd, seat_c], ev["elim_rank"][nd, seat_c]).clamp(1, N_FACTIONS)
                lead_sum += float((final_r == 1).float().sum().item())
                trunc_sum += float((ev["truncated"][nd] & eval_env.alive[nd, seat_c]).float().sum().item())
                rank_sum += float(final_r.float().sum().item())
                len_sum += float(ev["half_turn"][nd].float().sum().item())
                done_cnt += int(nd.sum().item())
                finished |= nd
                if finished.all():
                    break
        if done_cnt >= n_games:
            break

    if was_c:
        cand_model.train()
    if opp_model is not None and was_o:
        opp_model.train()
    denom = max(1, done_cnt)
    return {
        "win_pct": 100.0 * win_sum / denom,
        "lead_pct": 100.0 * lead_sum / denom,
        "trunc_pct": 100.0 * trunc_sum / denom,
        "avg_rank": rank_sum / denom,
        "avg_kills": kill_sum / denom,
        "avg_cities": city_sum / denom,
        "avg_len": len_sum / denom,
        "games": done_cnt,
    }


def sample_env_modes(n: int, stage: int, device: torch.device) -> torch.Tensor:
    """0: 8 cur | 1: 4 cur + 4 hist | 2: 4 cur + 2 hist + 2 heur | 3: 1 cur + 7 strong hist."""
    u = torch.rand((n,), device=device)
    if stage >= 4:
        # 30% / 30% / 10% / 30%
        modes = torch.full((n,), 3, dtype=torch.int8, device=device)
        modes = torch.where(u < 0.70, torch.full_like(modes, 2), modes)
        modes = torch.where(u < 0.60, torch.full_like(modes, 1), modes)
        modes = torch.where(u < 0.30, torch.full_like(modes, 0), modes)
        return modes
    # Standard Stages 2-3: 40% / 30% / 20% / 10%
    modes = torch.full((n,), 3, dtype=torch.int8, device=device)
    modes = torch.where(u < 0.90, torch.full_like(modes, 2), modes)
    modes = torch.where(u < 0.70, torch.full_like(modes, 1), modes)
    modes = torch.where(u < 0.40, torch.full_like(modes, 0), modes)
    return modes


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--hours", type=float, default=2.0)
    parser.add_argument("--bc-minutes", type=float, default=-1.0)
    parser.add_argument("--num-envs", type=int, default=512)
    parser.add_argument("--eval-envs", type=int, default=256)
    parser.add_argument("--rollout-len", type=int, default=128)
    parser.add_argument("--minibatch", type=int, default=1024)
    parser.add_argument("--ppo-epochs", type=int, default=2)
    parser.add_argument("--map-bank", type=int, default=4096)
    parser.add_argument("--eval-games", type=int, default=256)
    parser.add_argument("--final-eval-games", type=int, default=2048)
    parser.add_argument("--eval-interval-sec", type=float, default=600.0)
    parser.add_argument("--ckpt-interval-sec", type=float, default=300.0)
    parser.add_argument("--out-dir", default=".cache/generals_train_v2")
    parser.add_argument("--export-bin", default="godot/assets/models/generals_ffa_fp16.bin")
    parser.add_argument("--gamma", type=float, default=0.997)
    parser.add_argument("--ent-start", type=float, default=0.002)
    parser.add_argument("--ent-end", type=float, default=0.0002)
    parser.add_argument("--lr-start", type=float, default=1e-4)
    parser.add_argument("--lr-end", type=float, default=1.5e-5)
    parser.add_argument("--pbrs-alpha", type=float, default=0.25)
    parser.add_argument("--pbrs-alpha-s4", type=float, default=0.15)
    parser.add_argument("--ema-decay", type=float, default=0.99)
    parser.add_argument("--target-kl", type=float, default=0.025)
    parser.add_argument("--max-grad-norm", type=float, default=0.5)
    parser.add_argument("--resume", default="auto")
    args = parser.parse_args()

    os.makedirs(args.out_dir, exist_ok=True)
    ckpt_path = os.path.join(args.out_dir, "checkpoint.pt")
    best_path = os.path.join(args.out_dir, "best.pt")
    cur_path = os.path.join(args.out_dir, "current.pt")
    ema_path = os.path.join(args.out_dir, "ema.pt")

    stop_requested = [False]

    def _on_signal(signum, _frame):
        print(f"[signal] Received {signum}, saving atomic checkpoint and exiting...", flush=True)
        stop_requested[0] = True

    signal.signal(signal.SIGINT, _on_signal)
    signal.signal(signal.SIGTERM, _on_signal)

    device = torch.device("cuda")
    torch.set_float32_matmul_precision("high")
    torch.backends.cudnn.benchmark = True

    B = args.num_envs
    T = args.rollout_len
    STATIC_BS = 2 * B
    if args.minibatch != STATIC_BS:
        print(f"[warn] Aligning minibatch {args.minibatch} -> {STATIC_BS} (2*num_envs) for static torch.compile shape", flush=True)
        minibatch = STATIC_BS
    else:
        minibatch = args.minibatch

    total_sec = args.hours * 3600.0
    bc_sec = (args.bc_minutes * 60.0) if args.bc_minutes >= 0.0 else (total_sec * 0.05)
    s2_end_sec = bc_sec + total_sec * 0.15
    s3_end_sec = s2_end_sec + total_sec * 0.50
    # Stage 4 runs from s3_end_sec to total_sec (30%)

    print(
        f"[init] Building 32x32 8-player simulators (std={B}, close={B}, eval={args.eval_envs}, map_bank={args.map_bank})...",
        flush=True,
    )
    t_sim = time.monotonic()
    std_env = GeneralsGPUEnv(num_envs=B, device=device, bank_size=args.map_bank, seed=42, curriculum="standard")
    close_env = GeneralsGPUEnv(num_envs=B, device=device, bank_size=max(128, args.map_bank // 2), seed=1337, curriculum="close")
    eval_env = GeneralsGPUEnv(num_envs=args.eval_envs, device=device, bank_size=max(64, args.eval_envs), seed=77777, curriculum="standard")
    print(f"[init] Simulators ready in {time.monotonic() - t_sim:.2f}s", flush=True)
    print(
        f"[schedule] total={total_sec/60:.1f}m | S1_BC={bc_sec/60:.1f}m | S2_close={(s2_end_sec-bc_sec)/60:.1f}m "
        f"| S3_std={(s3_end_sec-s2_end_sec)/60:.1f}m | S4_hist={(total_sec-s3_end_sec)/60:.1f}m",
        flush=True,
    )

    raw_model = GeneralsUNetV2().to(device)
    ema_model = copy.deepcopy(raw_model).to(device).eval()
    opp_model = copy.deepcopy(raw_model).to(device).eval()
    strong_opp_model = copy.deepcopy(raw_model).to(device).eval()
    bc_ref_model = copy.deepcopy(raw_model).to(device).eval()

    bc_opt = torch.optim.AdamW(raw_model.parameters(), lr=5e-4, weight_decay=1e-4)
    ppo_opt = torch.optim.AdamW(raw_model.parameters(), lr=args.lr_start, eps=1e-5, weight_decay=1e-4)

    # History pool items: {"sd": cpu_fp16_sd, "win_pct": float, "iter": int, "tag": str}
    history_pool = []
    MAX_POOL = 24
    MAX_CKPT_POOL = 12

    stage = 1 if bc_sec > 0.0 else 2
    elapsed_prev = 0.0
    bc_elapsed_prev = 0.0
    env_steps = 0
    updates = 0
    bc_steps = 0
    ppo_iter = 0
    best_win = -1.0
    best_lead = -1.0
    best_rank = float(N_FACTIONS) + 1.0
    best_tag = "none"
    has_bc_ref = False
    s3_full_eval_done = False
    eval_counter = 0

    resume_target = ""
    if args.resume == "auto" and os.path.exists(ckpt_path):
        resume_target = ckpt_path
    elif args.resume and args.resume != "auto" and os.path.exists(args.resume):
        resume_target = args.resume

    if resume_target:
        print(f"[resume] Loading {resume_target}...", flush=True)
        ck = torch.load(resume_target, map_location="cpu", weights_only=False)
        raw_model.load_state_dict({k: v.to(device) for k, v in ck["model"].items()})
        if ck.get("ema") is not None:
            load_cpu_fp16_state_dict(ema_model, ck["ema"], device)
        else:
            load_snapshot_into(ema_model, raw_model)
        if ck.get("bc_ref") is not None:
            load_cpu_fp16_state_dict(bc_ref_model, ck["bc_ref"], device)
            has_bc_ref = True
        if ck.get("bc_opt") is not None:
            bc_opt.load_state_dict(ck["bc_opt"])
        if ck.get("ppo_opt") is not None:
            ppo_opt.load_state_dict(ck["ppo_opt"])
        stage = int(ck.get("stage", 2))
        elapsed_prev = float(ck.get("elapsed_sec", 0.0))
        bc_elapsed_prev = float(ck.get("bc_elapsed_sec", 0.0))
        env_steps = int(ck.get("env_steps", 0))
        updates = int(ck.get("updates", 0))
        bc_steps = int(ck.get("bc_steps", 0))
        ppo_iter = int(ck.get("ppo_iter", 0))
        best_win = float(ck.get("best_win", -1.0))
        best_lead = float(ck.get("best_lead", -1.0))
        best_rank = float(ck.get("best_rank", float(N_FACTIONS) + 1.0))
        best_tag = str(ck.get("best_tag", "none"))
        s3_full_eval_done = bool(ck.get("s3_full_eval_done", False))
        history_pool = list(ck.get("history_pool", []))
        print(
            f"[resume] stage={stage} elapsed={elapsed_prev:.0f}s steps={env_steps:,} iter={ppo_iter} "
            f"best_win={best_win:.1f}% ({best_tag}) pool={len(history_pool)}",
            flush=True,
        )

    pol_params = count_policy_params(raw_model)
    tot_params = sum(p.numel() for p in raw_model.parameters())
    print(
        f"[model] policy_params={pol_params:,} (~{pol_params * 2 / 1024 / 1024:.2f} MiB FP16) "
        f"total_with_critic={tot_params:,} OBS_CH={OBS_CHANNELS} CRITIC_CH={CRITIC_CHANNELS}",
        flush=True,
    )

    t_session_start = time.monotonic()

    def total_elapsed() -> float:
        return elapsed_prev + (time.monotonic() - t_session_start)

    def push_history(model_src: GeneralsUNetV2, win_pct: float, tag: str) -> None:
        entry = {
            "sd": pack_state_dict_cpu_fp16(model_src),
            "win_pct": float(win_pct),
            "iter": ppo_iter,
            "tag": tag,
        }
        history_pool.append(entry)
        if len(history_pool) > MAX_POOL:
            # Retain top-8 strongest + most recent entries
            by_str = sorted(range(len(history_pool)), key=lambda i: history_pool[i]["win_pct"], reverse=True)
            keep = set(by_str[:8])
            for i in range(len(history_pool) - 1, -1, -1):
                if len(keep) >= MAX_POOL:
                    break
                keep.add(i)
            history_pool[:] = [history_pool[i] for i in sorted(keep)]

    def refresh_opponents() -> None:
        if not history_pool:
            load_snapshot_into(opp_model, ema_model)
            load_snapshot_into(strong_opp_model, ema_model)
        else:
            # Random history (mix recent + strong)
            idx_r = int(torch.randint(0, len(history_pool), (1,)).item())
            load_cpu_fp16_state_dict(opp_model, history_pool[idx_r]["sd"], device)
            # Strong history (top-4 by win_pct)
            top_sorted = sorted(history_pool, key=lambda e: e["win_pct"], reverse=True)[: min(4, len(history_pool))]
            idx_s = int(torch.randint(0, len(top_sorted), (1,)).item())
            load_cpu_fp16_state_dict(strong_opp_model, top_sorted[idx_s]["sd"], device)
        opp_model.eval()
        strong_opp_model.eval()

    def save_checkpoint(cur_stage: int, cur_bc_elapsed: float) -> None:
        ck_obj = {
            "stage": cur_stage,
            "elapsed_sec": total_elapsed(),
            "bc_elapsed_sec": cur_bc_elapsed,
            "env_steps": env_steps,
            "updates": updates,
            "bc_steps": bc_steps,
            "ppo_iter": ppo_iter,
            "best_win": best_win,
            "best_lead": best_lead,
            "best_rank": best_rank,
            "best_tag": best_tag,
            "s3_full_eval_done": s3_full_eval_done,
            "model": {k: v.detach().cpu() for k, v in raw_model.state_dict().items()},
            "ema": pack_state_dict_cpu_fp16(ema_model),
            "bc_ref": pack_state_dict_cpu_fp16(bc_ref_model) if has_bc_ref else None,
            "bc_opt": bc_opt.state_dict(),
            "ppo_opt": ppo_opt.state_dict(),
            "history_pool": sorted(history_pool, key=lambda e: e["win_pct"], reverse=True)[:6]
            + history_pool[-max(0, MAX_CKPT_POOL - 6):]
            if len(history_pool) > MAX_CKPT_POOL
            else history_pool,
        }
        atomic_torch_save(ck_obj, ckpt_path)
        atomic_torch_save({"model": ck_obj["model"], "win_pct": best_win, "ppo_iter": ppo_iter}, cur_path)
        atomic_torch_save({"model": {k: v.detach().cpu() for k, v in ema_model.state_dict().items()}, "win_pct": best_win, "ppo_iter": ppo_iter}, ema_path)
        print(
            f"[ckpt] S{cur_stage} saved -> {ckpt_path} (t={ck_obj['elapsed_sec']:.0f}s steps={env_steps:,} best={best_win:.1f}% pool={len(history_pool)})",
            flush=True,
        )

    def maybe_update_best(model_src: GeneralsUNetV2, res: dict, label: str) -> bool:
        nonlocal best_win, best_lead, best_rank, best_tag
        w = float(res["win_pct"])
        ld = float(res["lead_pct"])
        r = float(res["avg_rank"])
        is_better = (
            (w > best_win + 1e-6)
            or (abs(w - best_win) <= 1e-6 and ld > best_lead + 1e-6)
            or (abs(w - best_win) <= 1e-6 and abs(ld - best_lead) <= 1e-6 and r < best_rank)
        )
        if is_better:
            best_win = w
            best_lead = ld
            best_rank = r
            best_tag = label
            sz = atomic_export_fp16(model_src, args.export_bin)
            atomic_torch_save(
                {
                    "model": {k: v.detach().cpu() for k, v in model_src.state_dict().items()},
                    "win_pct": best_win,
                    "avg_rank": best_rank,
                    "tag": best_tag,
                    "env_steps": env_steps,
                    "ppo_iter": ppo_iter,
                },
                best_path,
            )
            print(
                f"[export] NEW BEST ({label}) win={best_win:.2f}% lead={res['lead_pct']:.2f}% rank={best_rank:.2f} "
                f"-> {args.export_bin} ({sz / 1024 / 1024:.3f} MiB)",
                flush=True,
            )
            return True
        return False

    # Compile static-batch forward runners (STATIC_BS = 2*B = 1024)
    def _fwd_policy_only(model):
        def fn(x):
            lg, _ = model(x, None)
            return lg
        return fn

    t_comp = time.monotonic()
    compiled_actor_train = torch.compile(raw_model, mode="default")
    compiled_actor_pol = torch.compile(_fwd_policy_only(raw_model), mode="default")
    compiled_opp_pol = torch.compile(_fwd_policy_only(opp_model), mode="default")
    compiled_strong_pol = torch.compile(_fwd_policy_only(strong_opp_model), mode="default")
    compiled_bc_ref_pol = torch.compile(_fwd_policy_only(bc_ref_model), mode="default")

    # Preallocate COMPRESSED rollout buffers in VRAM (~2.52 GiB at T=128, B=512)
    b_tt = torch.empty((T, B, N_CELLS), dtype=torch.int8, device=device)
    b_ow = torch.empty((T, B, N_CELLS), dtype=torch.int8, device=device)
    b_ar = torch.empty((T, B, N_CELLS), dtype=torch.int16, device=device)
    b_p1 = torch.empty((T, B, N_CELLS), dtype=torch.int16, device=device)
    b_p3 = torch.empty((T, B, N_CELLS), dtype=torch.int16, device=device)
    b_alive_env = torch.empty((T, B, N_FACTIONS), dtype=torch.bool, device=device)
    b_fa = torch.empty((T, B, N_FACTIONS), dtype=torch.int32, device=device)
    b_fl = torch.empty((T, B, N_FACTIONS), dtype=torch.int32, device=device)
    b_ht = torch.empty((T, B), dtype=torch.int16, device=device)
    b_lf = torch.empty((T, B, N_FACTIONS), dtype=torch.int16, device=device)
    b_lt = torch.empty((T, B, N_FACTIONS), dtype=torch.int16, device=device)
    b_mf = torch.empty((T, B, N_FACTIONS, N_CELLS), dtype=torch.uint8, device=device)
    b_mo = torch.empty((T, B, N_FACTIONS, N_CELLS), dtype=torch.int8, device=device)
    b_ma = torch.empty((T, B, N_FACTIONS, N_CELLS), dtype=torch.uint8, device=device)
    b_mg = torch.empty((T, B, N_FACTIONS, N_CELLS), dtype=torch.uint8, device=device)

    b_act = torch.empty((T, B, N_FACTIONS), dtype=torch.int64, device=device)
    b_lp = torch.empty((T, B, N_FACTIONS), dtype=torch.float32, device=device)
    b_val = torch.empty((T, B, N_FACTIONS), dtype=torch.float32, device=device)
    b_rew = torch.empty((T, B, N_FACTIONS), dtype=torch.float32, device=device)
    b_term = torch.empty((T, B, N_FACTIONS), dtype=torch.bool, device=device)
    b_trunc = torch.empty((T, B, N_FACTIONS), dtype=torch.bool, device=device)
    b_is_learn = torch.empty((T, B, N_FACTIONS), dtype=torch.bool, device=device)
    b_adv = torch.empty((T, B, N_FACTIONS), dtype=torch.float32, device=device)
    b_ret = torch.empty((T, B, N_FACTIONS), dtype=torch.float32, device=device)

    buf_bytes = sum(
        t.numel() * t.element_size()
        for t in (
            b_tt, b_ow, b_ar, b_p1, b_p3, b_alive_env, b_fa, b_fl, b_ht, b_lf, b_lt,
            b_mf, b_mo, b_ma, b_mg, b_act, b_lp, b_val, b_rew, b_term, b_trunc, b_is_learn, b_adv, b_ret
        )
    )
    print(f"[vram] Compressed rollout buffer: {buf_bytes / (1024.0 ** 3):.3f} GiB (T={T}, B={B})", flush=True)

    # =========================
    # STAGE 1: Multi-style Heuristic BC Warmstart (5%)
    # =========================
    cur_bc_elapsed = bc_elapsed_prev
    last_ckpt_t = time.monotonic()

    if stage == 1 and bc_elapsed_prev < bc_sec and not stop_requested[0]:
        rem_bc = bc_sec - bc_elapsed_prev
        print(f"[S1-BC] Starting multi-style BC warmstart (remaining {rem_bc/60:.2f}m)...", flush=True)
        bc_sess_start = None
        bc_env_steps = 0
        raw_model.train()
        std_env.reset_all()
        while not stop_requested[0] and cur_bc_elapsed < bc_sec:
            ob0, _, vm0 = std_env.encode_obs(0, out_dtype=torch.bfloat16, need_priv=False)
            ob1, _, vm1 = std_env.encode_obs(1, out_dtype=torch.bfloat16, need_priv=False)
            actions = torch.empty((B, N_FACTIONS), dtype=torch.int64, device=device)
            for p in range(N_FACTIONS):
                ns = 1.0 if (p % 2 == 0) else 2.0
                actions[:, p] = heuristic_policy_gpu(std_env, p, noise_scale=ns, style=p % 4)

            mb_obs = torch.cat((ob0, ob1), dim=0)
            mb_vm = torch.cat((vm0, vm1), dim=0)
            mb_tgt = torch.cat((actions[:, 0], actions[:, 1]), dim=0)

            bc_opt.zero_grad(set_to_none=True)
            with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                logits = compiled_actor_pol(mb_obs)
                masked = logits.float().masked_fill(~mb_vm, -1e9)
                loss = F.cross_entropy(masked, mb_tgt)
            loss.backward()
            torch.nn.utils.clip_grad_norm_(raw_model.parameters(), 1.0)
            bc_opt.step()

            ev = std_env.step(actions)
            if ev["done"].any():
                std_env.reset_masked(ev["done"])
            env_steps += B
            bc_steps += 1
            updates += 1

            now = time.monotonic()
            if bc_sess_start is None:
                bc_sess_start = now
                print(f"[compile] First BC step (batch={STATIC_BS}) in {now - t_comp:.2f}s loss={float(loss.item()):.4f}", flush=True)
            else:
                bc_env_steps += B
                cur_bc_elapsed = bc_elapsed_prev + (now - bc_sess_start)

            if bc_steps % 100 == 0:
                dt = max(now - bc_sess_start, 1e-3)
                rss, cache = get_ram_and_page_cache()
                vram = torch.cuda.memory_allocated() / (1024.0 ** 2)
                peak = torch.cuda.max_memory_allocated() / (1024.0 ** 2)
                print(
                    f"[S1-BC] t={total_elapsed():.0f}s step={bc_steps} env_s={bc_env_steps/dt:.0f} "
                    f"loss={float(loss.item()):.4f} vram={vram:.0f}MiB peak={peak:.0f}MiB ram={rss:.0f}MiB cache={cache:.2f}GiB",
                    flush=True,
                )
            if (now - last_ckpt_t) >= args.ckpt_interval_sec:
                save_checkpoint(1, cur_bc_elapsed)
                last_ckpt_t = now

        if stop_requested[0]:
            save_checkpoint(1, cur_bc_elapsed)
            return

        # Freeze bc_ref & sync EMA
        load_snapshot_into(bc_ref_model, raw_model)
        bc_ref_model.eval()
        has_bc_ref = True
        load_snapshot_into(ema_model, raw_model)
        ema_model.eval()

        eval_r = eval_rotated_games(raw_model, eval_env, n_games=min(256, args.eval_games), opp_mode="heuristic", temperature=0.25)
        print(
            f"[S1-END] t={total_elapsed():.0f}s steps={bc_steps} win={eval_r['win_pct']:.2f}% lead={eval_r['lead_pct']:.2f}% "
            f"rank={eval_r['avg_rank']:.2f} kills={eval_r['avg_kills']:.2f} cities={eval_r['avg_cities']:.2f} len={eval_r['avg_len']:.0f}",
            flush=True,
        )
        maybe_update_best(raw_model, eval_r, "S1_BC")
        push_history(raw_model, eval_r["win_pct"], "S1_BC")
        stage = 2
        save_checkpoint(stage, cur_bc_elapsed)
        last_ckpt_t = time.monotonic()

    if not has_bc_ref:
        load_snapshot_into(bc_ref_model, raw_model)
        bc_ref_model.eval()
        has_bc_ref = True
    if not history_pool:
        push_history(raw_model, max(0.0, best_win), "INIT")
    refresh_opponents()

    # =========================
    # STAGES 2, 3, 4: Curriculum -> Mixed Self-Play -> Strong History PPO
    # =========================
    gamma = args.gamma
    gae_lambda = 0.95
    clip_coef = 0.2
    vf_coef = 0.5
    ppo_budget = max(60.0, total_sec - cur_bc_elapsed)
    last_eval_t = time.monotonic()
    t_ppo_run = None
    ppo_steady_steps = 0

    close_env.reset_all()
    std_env.reset_all()
    prev_phi_close = close_env.potential()
    prev_phi_std = std_env.potential()
    modes_close = sample_env_modes(B, 2, device)
    modes_std = sample_env_modes(B, 3, device)

    def _run_eval_pair(n_games: int, tag: str, force_vs_top: bool = False) -> None:
        nonlocal last_eval_t, eval_counter
        last_eval_t = time.monotonic()
        eval_counter += 1
        r_cur = eval_rotated_games(raw_model, eval_env, n_games=n_games, opp_mode="heuristic", temperature=0.25)
        r_ema = eval_rotated_games(ema_model, eval_env, n_games=n_games, opp_mode="heuristic", temperature=0.25)
        msg = (
            f"[EVAL-{tag}] t={total_elapsed():.0f}s iter={ppo_iter} N={r_cur['games']} | "
            f"CUR win={r_cur['win_pct']:.2f}% lead={r_cur['lead_pct']:.2f}% rk={r_cur['avg_rank']:.2f} "
            f"k={r_cur['avg_kills']:.2f} c={r_cur['avg_cities']:.2f} len={r_cur['avg_len']:.0f} tr={r_cur['trunc_pct']:.1f}% | "
            f"EMA win={r_ema['win_pct']:.2f}% lead={r_ema['lead_pct']:.2f}% rk={r_ema['avg_rank']:.2f} "
            f"k={r_ema['avg_kills']:.2f} c={r_ema['avg_cities']:.2f} len={r_ema['avg_len']:.0f}"
        )
        if len(history_pool) >= 2 and (force_vs_top or (eval_counter % 2 == 0)):
            top_e = max(history_pool, key=lambda e: e["win_pct"])
            load_cpu_fp16_state_dict(strong_opp_model, top_e["sd"], device)
            p_cur = eval_rotated_games(raw_model, eval_env, n_games=min(256, n_games), opp_mode="model", opp_model=strong_opp_model, temperature=0.25)
            p_ema = eval_rotated_games(ema_model, eval_env, n_games=min(256, n_games), opp_mode="model", opp_model=strong_opp_model, temperature=0.25)
            msg += (
                f" | vsTOP({top_e['tag']}) CUR={p_cur['win_pct']:.1f}%/rk={p_cur['avg_rank']:.2f} "
                f"EMA={p_ema['win_pct']:.1f}%/rk={p_ema['avg_rank']:.2f}"
            )
            if p_cur["win_pct"] >= 16.0:
                push_history(raw_model, r_cur["win_pct"], f"EXP_i{ppo_iter}")
        print(msg, flush=True)

        push_history(raw_model, r_cur["win_pct"], f"CUR_i{ppo_iter}")
        if r_ema["win_pct"] >= r_cur["win_pct"] - 1.0:
            push_history(ema_model, r_ema["win_pct"], f"EMA_i{ppo_iter}")
        maybe_update_best(raw_model, r_cur, f"CUR_i{ppo_iter}")
        maybe_update_best(ema_model, r_ema, f"EMA_i{ppo_iter}")

    print(
        f"[PPO] Starting/resuming v2 PPO (t={total_elapsed():.0f}s / {total_sec:.0f}s, gamma={gamma}, "
        f"ent={args.ent_start}->{args.ent_end}, lr={args.lr_start}->{args.lr_end}, ema={args.ema_decay})...",
        flush=True,
    )

    while not stop_requested[0] and total_elapsed() < total_sec:
        te = total_elapsed()
        if te < s2_end_sec:
            cur_stage = 2
            active_env = close_env
            prev_phi = prev_phi_close
            env_modes = modes_close
        elif te < s3_end_sec:
            cur_stage = 3
            active_env = std_env
            prev_phi = prev_phi_std
            env_modes = modes_std
        else:
            if not s3_full_eval_done and stage < 4:
                s3_full_eval_done = True
                print("[STAGE] End of Stage 3 -> running full independent eval before Stage 4...", flush=True)
                _run_eval_pair(args.final_eval_games, "S3_FULL", force_vs_top=True)
            cur_stage = 4
            active_env = std_env
            prev_phi = prev_phi_std
            env_modes = modes_std

        if cur_stage != stage:
            print(f"[STAGE] Transition S{stage} -> S{cur_stage} at t={te:.0f}s", flush=True)
            stage = cur_stage
            if stage == 4:
                env_modes[:] = sample_env_modes(B, 4, device)

        ppo_iter += 1
        ppo_elapsed = max(0.0, te - cur_bc_elapsed)
        prog = min(1.0, ppo_elapsed / ppo_budget)
        cos_t = 0.5 * (1.0 + math.cos(math.pi * prog))
        lr_now = args.lr_start * cos_t + args.lr_end * (1.0 - cos_t)
        ent_coef = args.ent_start * (1.0 - prog) + args.ent_end * prog
        kl_bc_coef = 0.001 if cur_stage == 2 else 0.0
        pbrs_alpha = args.pbrs_alpha_s4 if cur_stage >= 4 else args.pbrs_alpha
        for pg in ppo_opt.param_groups:
            pg["lr"] = lr_now

        # Rollout in pure eval mode with compressed raw-state snapshots
        raw_model.eval()
        with torch.no_grad():
            for t in range(T):
                # Store compressed pre-step snapshot
                snap = active_env.capture_snapshot()
                b_tt[t] = snap["tt"]
                b_ow[t] = snap["ow"]
                b_ar[t] = snap["ar"]
                b_p1[t] = snap["p1"]
                b_p3[t] = snap["p3"]
                b_alive_env[t] = snap["alive"]
                b_fa[t] = snap["f_army"]
                b_fl[t] = snap["f_land"]
                b_ht[t] = snap["ht"]
                b_lf[t] = snap["lf"]
                b_lt[t] = snap["lt"]
                b_mf[t] = snap["mem_flags"]
                b_mo[t] = snap["mem_eowner"]
                b_ma[t] = snap["mem_earmy"]
                b_mg[t] = snap["mem_age"]

                # Compute actor logits + privileged critic value for all 8 seats in 4 static chunks of 2*B
                actions = torch.empty((B, N_FACTIONS), dtype=torch.int64, device=device)
                m_mode0 = (env_modes == 0)
                m_mode1 = (env_modes == 1)
                m_mode2 = (env_modes == 2)
                m_mode3 = (env_modes == 3)

                for pair_idx in range(4):
                    s0, s1 = pair_idx * 2, pair_idx * 2 + 1
                    ob0, pv0, vm0 = active_env.encode_obs(s0, out_dtype=torch.bfloat16, need_priv=True)
                    ob1, pv1, vm1 = active_env.encode_obs(s1, out_dtype=torch.bfloat16, need_priv=True)
                    ob_p = torch.cat((ob0, ob1), dim=0)
                    pv_p = torch.cat((pv0, pv1), dim=0)
                    vm_p = torch.cat((vm0, vm1), dim=0)

                    with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                        lg_cur, v_cur = compiled_actor_train(ob_p, pv_p)
                    a_cur, lp_cur = masked_sample(lg_cur, vm_p, temperature=1.0)
                    a0, a1 = a_cur[:B], a_cur[B:]
                    lp0, lp1 = lp_cur[:B], lp_cur[B:]
                    v0, v1 = v_cur[:B].float(), v_cur[B:].float()

                    # Assign opponent actions according to episode mode (zero extra compile shapes!)
                    if pair_idx == 0:
                        # s0 always Current; s1 is History in mode3
                        need_s1_str = m_mode3.any()
                        if need_s1_str:
                            with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                                lg_o = compiled_strong_pol(ob_p)
                            ao, _ = masked_sample(lg_o, vm_p, temperature=0.4)
                            a1 = torch.where(m_mode3, ao[B:], a1)
                        b_is_learn[t, :, s0] = True
                        b_is_learn[t, :, s1] = ~m_mode3
                    elif pair_idx == 1:
                        # s2, s3 Current in modes 0,1,2; Strong History in mode3
                        if m_mode3.any():
                            with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                                lg_o = compiled_strong_pol(ob_p)
                            ao, _ = masked_sample(lg_o, vm_p, temperature=0.4)
                            a0 = torch.where(m_mode3, ao[:B], a0)
                            a1 = torch.where(m_mode3, ao[B:], a1)
                        b_is_learn[t, :, s0] = ~m_mode3
                        b_is_learn[t, :, s1] = ~m_mode3
                    elif pair_idx == 2:
                        # s4, s5: Current in mode0; History in modes 1,2; Strong History in mode3
                        if (m_mode1 | m_mode2).any():
                            with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                                lg_h = compiled_opp_pol(ob_p)
                            ah, _ = masked_sample(lg_h, vm_p, temperature=0.45)
                            mh = m_mode1 | m_mode2
                            a0 = torch.where(mh, ah[:B], a0)
                            a1 = torch.where(mh, ah[B:], a1)
                        if m_mode3.any():
                            with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                                lg_s = compiled_strong_pol(ob_p)
                            as_, _ = masked_sample(lg_s, vm_p, temperature=0.4)
                            a0 = torch.where(m_mode3, as_[:B], a0)
                            a1 = torch.where(m_mode3, as_[B:], a1)
                        b_is_learn[t, :, s0] = m_mode0
                        b_is_learn[t, :, s1] = m_mode0
                    else:
                        # s6, s7: Current in mode0; History in mode1; Heuristic in mode2; Strong History in mode3
                        if m_mode1.any():
                            with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                                lg_h = compiled_opp_pol(ob_p)
                            ah, _ = masked_sample(lg_h, vm_p, temperature=0.45)
                            a0 = torch.where(m_mode1, ah[:B], a0)
                            a1 = torch.where(m_mode1, ah[B:], a1)
                        if m_mode2.any():
                            h6 = heuristic_policy_gpu(active_env, 6, noise_scale=1.0, style=1)
                            h7 = heuristic_policy_gpu(active_env, 7, noise_scale=2.0, style=2)
                            a0 = torch.where(m_mode2, h6, a0)
                            a1 = torch.where(m_mode2, h7, a1)
                        if m_mode3.any():
                            with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                                lg_s = compiled_strong_pol(ob_p)
                            as_, _ = masked_sample(lg_s, vm_p, temperature=0.4)
                            a0 = torch.where(m_mode3, as_[:B], a0)
                            a1 = torch.where(m_mode3, as_[B:], a1)
                        b_is_learn[t, :, s0] = m_mode0
                        b_is_learn[t, :, s1] = m_mode0

                    actions[:, s0] = a0
                    actions[:, s1] = a1
                    b_act[t, :, s0] = a0
                    b_act[t, :, s1] = a1
                    b_lp[t, :, s0] = lp0
                    b_lp[t, :, s1] = lp1
                    b_val[t, :, s0] = v0
                    b_val[t, :, s1] = v1

                al_pre = snap["alive"]
                ev = active_env.step(actions)
                env_steps += B

                cur_phi = ev["phi"]
                died = ev["died"]
                won = ev["won"]
                terminated = ev["terminated"]
                truncated = ev["truncated"]
                done_e = ev["done"]

                # Per-seat termination & truncation
                seat_term = terminated[:, None] | died
                seat_trunc = (~seat_term) & truncated[:, None]
                r_pbrs = pbrs_alpha * (gamma * cur_phi * (~seat_term).float() - prev_phi)
                # Pure win (+1.0) + telescoping PBRS; ZERO kill/city/rank/speed/survival hacks!
                rew = (won.float() + r_pbrs) * al_pre.float()

                b_rew[t] = rew
                b_term[t] = seat_term
                b_trunc[t] = seat_trunc

                if done_e.any():
                    active_env.reset_masked(done_e)
                    new_modes = sample_env_modes(int(done_e.sum().item()), cur_stage, device)
                    env_modes[done_e] = new_modes
                    prev_phi = active_env.potential()
                else:
                    prev_phi = cur_phi

            # Bootstrap next values for truncated / ongoing trajectories
            next_val = torch.empty((B, N_FACTIONS), dtype=torch.float32, device=device)
            for pair_idx in range(4):
                s0, s1 = pair_idx * 2, pair_idx * 2 + 1
                ob0, pv0, _ = active_env.encode_obs(s0, out_dtype=torch.bfloat16, need_priv=True)
                ob1, pv1, _ = active_env.encode_obs(s1, out_dtype=torch.bfloat16, need_priv=True)
                with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                    _, nv = compiled_actor_train(torch.cat((ob0, ob1), dim=0), torch.cat((pv0, pv1), dim=0))
                next_val[:, s0] = nv[:B].float()
                next_val[:, s1] = nv[B:].float()

            # Exact GAE: zero bootstrap ONLY on true termination (win/death); normal bootstrap on truncation!
            gae = torch.zeros((B, N_FACTIONS), dtype=torch.float32, device=device)
            for t in range(T - 1, -1, -1):
                non_term = (~b_term[t]).float()
                cont = (~(b_term[t] | b_trunc[t])).float()
                nv = next_val if t == T - 1 else b_val[t + 1]
                delta = b_rew[t] + gamma * nv * non_term - b_val[t]
                gae = delta + gamma * gae_lambda * cont * gae
                b_adv[t] = gae * (b_alive_env[t] & b_is_learn[t]).float()
            b_ret.copy_(b_adv + b_val)

        if cur_stage == 2:
            prev_phi_close = prev_phi
        else:
            prev_phi_std = prev_phi

        # Gather valid learning transitions
        valid_mask_3d = b_alive_env & b_is_learn
        flat_idx = valid_mask_3d.reshape(-1).nonzero(as_tuple=False).squeeze(-1)
        n_valid = int(flat_idx.numel())
        if n_valid < minibatch:
            continue

        adv_flat_all = b_adv.reshape(-1)
        a_sel = adv_flat_all[flat_idx]
        a_mean = a_sel.mean()
        a_std = a_sel.std().clamp(min=1e-5)

        act_flat = b_act.reshape(-1)
        lp_flat = b_lp.reshape(-1)
        ret_flat = b_ret.reshape(-1)

        # Decode linear index -> (t, b, s)
        bs_stride = B * N_FACTIONS

        # Cap max minibatches per iter if needed so PPO update stays balanced & snappy
        max_mbs_per_ep = max(1, min(128, n_valid // minibatch))

        set_ppo_train_mode(raw_model)
        pg_sum, vf_sum, ent_sum, kl_sum, bckl_sum, mb_cnt = 0.0, 0.0, 0.0, 0.0, 0.0, 0
        early_stop = False

        for _ep in range(args.ppo_epochs):
            perm = flat_idx[torch.randperm(n_valid, device=device)]
            ep_kl_sum = 0.0
            ep_mb = 0
            for mb_i in range(max_mbs_per_ep):
                bi = perm[mb_i * minibatch : (mb_i + 1) * minibatch]
                t_idx = bi // bs_stride
                rem = bi % bs_stride
                b_idx = rem // N_FACTIONS
                s_idx = rem % N_FACTIONS

                # Re-encode 32-ch obs + 12-ch privileged critic obs + mask strictly on GPU
                mb_obs, mb_priv, mb_vm = active_env.encode_from_batch(
                    b_tt[t_idx, b_idx],
                    b_ow[t_idx, b_idx],
                    b_ar[t_idx, b_idx],
                    b_p1[t_idx, b_idx],
                    b_p3[t_idx, b_idx],
                    b_alive_env[t_idx, b_idx],
                    b_fa[t_idx, b_idx],
                    b_fl[t_idx, b_idx],
                    b_ht[t_idx, b_idx],
                    b_lf[t_idx, b_idx, s_idx],
                    b_lt[t_idx, b_idx, s_idx],
                    b_mf[t_idx, b_idx, s_idx],
                    b_mo[t_idx, b_idx, s_idx],
                    b_ma[t_idx, b_idx, s_idx],
                    b_mg[t_idx, b_idx, s_idx],
                    s_idx,
                    out_dtype=torch.bfloat16,
                    need_priv=True,
                    need_mask=True,
                )
                mb_act = act_flat[bi]
                mb_old_lp = lp_flat[bi]
                mb_adv = (adv_flat_all[bi] - a_mean) / a_std
                mb_ret = ret_flat[bi]

                bc_log_probs = None
                if kl_bc_coef > 0.0:
                    with torch.no_grad():
                        with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                            bc_lg = compiled_bc_ref_pol(mb_obs)
                        bc_log_probs = F.log_softmax(bc_lg.float().masked_fill(~mb_vm, -1e9), dim=-1)

                ppo_opt.zero_grad(set_to_none=True)
                with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                    logits, vals = compiled_actor_train(mb_obs, mb_priv)
                    masked = logits.float().masked_fill(~mb_vm, -1e9)
                    log_probs = F.log_softmax(masked, dim=-1)
                    probs = log_probs.exp()
                    new_lp = log_probs.gather(1, mb_act.unsqueeze(-1)).squeeze(-1)
                    ent = -(probs * log_probs.clamp(min=-1e4)).sum(dim=-1).mean()
                    log_ratio = (new_lp - mb_old_lp).clamp(-10.0, 10.0)
                    ratio = log_ratio.exp()
                    approx_kl = ((ratio - 1.0) - log_ratio).mean()
                    kl_bc = (
                        (probs * (log_probs - bc_log_probs)).sum(dim=-1).mean().clamp(min=0.0)
                        if bc_log_probs is not None
                        else torch.zeros((), device=device)
                    )

                    surr1 = ratio * mb_adv
                    surr2 = ratio.clamp(1.0 - clip_coef, 1.0 + clip_coef) * mb_adv
                    pg_loss = -torch.min(surr1, surr2).mean()
                    v_loss = 0.5 * F.smooth_l1_loss(vals.float(), mb_ret, beta=0.5)
                    loss = pg_loss + vf_coef * v_loss - ent_coef * ent + kl_bc_coef * kl_bc

                if torch.isnan(loss) or torch.isinf(loss):
                    print(f"[ALERT] NaN/Inf loss at iter={ppo_iter} mb={mb_i}! Skipping update.", flush=True)
                    ppo_opt.zero_grad(set_to_none=True)
                    continue

                loss.backward()
                grad_norm = torch.nn.utils.clip_grad_norm_(raw_model.parameters(), args.max_grad_norm)
                if not torch.isfinite(grad_norm):
                    print(f"[ALERT] Non-finite grad_norm at iter={ppo_iter} mb={mb_i}! Skipping step.", flush=True)
                    ppo_opt.zero_grad(set_to_none=True)
                    continue
                ppo_opt.step()
                updates += 1

                kl_v = float(approx_kl.item())
                pg_sum += float(pg_loss.item())
                vf_sum += float(v_loss.item())
                ent_sum += float(ent.item())
                kl_sum += kl_v
                bckl_sum += float(kl_bc.item())
                mb_cnt += 1
                ep_kl_sum += kl_v
                ep_mb += 1

            if ep_mb > 0 and (ep_kl_sum / ep_mb) > args.target_kl:
                early_stop = True
                break

        # Update EMA model once per rollout
        update_ema(ema_model, raw_model, decay=args.ema_decay)
        if (ppo_iter % 2) == 0:
            refresh_opponents()

        now = time.monotonic()
        if t_ppo_run is None:
            t_ppo_run = now
        else:
            ppo_steady_steps += T * B

        if ppo_iter == 1 or (ppo_iter % 5) == 0:
            steady_s = (ppo_steady_steps / max(now - t_ppo_run, 1e-3)) if ppo_steady_steps > 0 else 0.0
            rss, cache = get_ram_and_page_cache()
            vram = torch.cuda.memory_allocated() / (1024.0 ** 2)
            peak = torch.cuda.max_memory_allocated() / (1024.0 ** 2)
            d = max(1, mb_cnt)
            print(
                f"[PPO-S{cur_stage}] t={total_elapsed():.0f}s iter={ppo_iter} upd={updates} env_s={steady_s:.0f} "
                f"n={n_valid} pg={pg_sum/d:.4f} vf={vf_sum/d:.4f} ent={ent_sum/d:.3f} "
                f"kl={kl_sum/d:.4f} bckl={bckl_sum/d:.3f} es={int(early_stop)} lr={lr_now:.2e} "
                f"alpha={pbrs_alpha:.2f} vram={vram:.0f}MiB peak={peak:.0f}MiB ram={rss:.0f}MiB cache={cache:.2f}GiB",
                flush=True,
            )

        if (now - last_eval_t) >= args.eval_interval_sec:
            _run_eval_pair(args.eval_games, f"S{cur_stage}")

        if (now - last_ckpt_t) >= args.ckpt_interval_sec:
            save_checkpoint(cur_stage, cur_bc_elapsed)
            last_ckpt_t = now

    # Final checkpoint & full independent eval
    save_checkpoint(stage, cur_bc_elapsed)
    if not stop_requested[0]:
        _run_eval_pair(args.final_eval_games, "FINAL_FULL", force_vs_top=True)
    print(
        f"[DONE] elapsed={total_elapsed():.1f}s env_steps={env_steps:,} iter={ppo_iter} "
        f"best_win={best_win:.2f}% best_rank={best_rank:.2f} ({best_tag}) stopped={int(stop_requested[0])}",
        flush=True,
    )


if __name__ == "__main__":
    main()
