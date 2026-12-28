#!/usr/bin/env python3
"""Stage 5 Tactical Mastery Continuation Trainer (2h on RTX 5090, zero arch change -> GNET v2 3.296 MiB).
Seeds from ~/generals_train_v2/runs/ffa8_32_v2_2h/checkpoint.pt (69.09% win rate) and teaches:
  1. 50% half-split garrison defense on general & cities (awakening dead half_split=0.00% channels)
  2. Multi-city lance-gather pooling -> long-range general snipe
  3. Anti-sneak defense against Aggro-17 rushes, 1-chain hunters, and vulture timing pushes
  4. 25-turn timing pushes & border hedging
Phase 5A (4 min): Gentle anchored tactical distillation (KL to v2 best + CE on split/defense/snipe)
Phase 5B (116 min): High-intensity tactical PPO (30% 8xCur, 30% 4xCur+4xHist, 25% 4xCur+2xHist+2xTact, 15% 1xCur+4xHist+3xTact)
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
    GENERAL,
    N_CELLS,
    N_FACTIONS,
    NOOP_ACTION,
    MAX_STEPS,
    OBS_CHANNELS,
    CRITIC_CHANNELS,
    heuristic_policy_gpu,
    tactical_bot_gpu,
)
from model import GeneralsUNetV2, count_policy_params, export_fp16_bin
from train import (
    get_ram_and_page_cache,
    atomic_torch_save,
    atomic_export_fp16,
    masked_sample,
    load_snapshot_into,
    pack_state_dict_cpu_fp16,
    load_cpu_fp16_state_dict,
    set_ppo_train_mode,
    update_ema,
)


@torch.no_grad()
def eval_tactical_games(
    cand_model: GeneralsUNetV2,
    eval_env: GeneralsGPUEnv,
    n_games: int,
    opp_mode: str = "heuristic",
    opp_model: GeneralsUNetV2 = None,
    temperature: float = 0.25,
):
    """Single-seat rotated evaluation with tactical telemetry (split%, sw%, gen_def)."""
    was_c = cand_model.training
    cand_model.eval()
    was_o = opp_model.training if opp_model is not None else False
    if opp_model is not None:
        opp_model.eval()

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

    mv_cnt = 0
    split_cnt = 0
    chain_cnt = 0
    switch_cnt = 0
    gen_def_sum = 0.0
    gen_def_cnt = 0

    for w_idx in range(waves):
        seat_c = w_idx % N_FACTIONS
        map_off = (w_idx // N_FACTIONS) * B
        eval_env.reset_all(deterministic_offset=map_off, seat_rotate=seat_c)
        finished = torch.zeros((B,), dtype=torch.bool, device=eval_env.device)
        prev_dst = torch.full((B,), -1, dtype=torch.int64, device=eval_env.device)

        for step_i in range(MAX_STEPS):
            actions = torch.empty((B, N_FACTIONS), dtype=torch.int64, device=eval_env.device)
            ob_c, _, vm_c = eval_env.encode_obs(seat_c, out_dtype=torch.bfloat16, need_priv=False)
            with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                lg_c, _ = cand_model(ob_c, None)
            act_c, _ = masked_sample(lg_c, vm_c, temperature=temperature)
            actions[:, seat_c] = act_c

            # Telemetry on active candidate seat
            act_alive = eval_env.alive[:, seat_c] & (~finished)
            is_mv = (act_c < NOOP_ACTION) & act_alive
            ch = act_c.clamp(0, NOOP_ACTION - 1) // N_CELLS
            src = act_c.clamp(0, NOOP_ACTION - 1) % N_CELLS
            d = ch >> 1
            dst = eval_env.dst_lut[src, d]
            mv_cnt += int(is_mv.sum().item())
            split_cnt += int((is_mv & ((ch & 1) == 1)).sum().item())
            has_p = is_mv & (prev_dst >= 0)
            chain_cnt += int((has_p & (src == prev_dst)).sum().item())
            switch_cnt += int((has_p & (src != prev_dst)).sum().item())
            prev_dst = torch.where(is_mv, dst, prev_dst)
            if (step_i >= 50) and ((step_i % 20) == 0) and act_alive.any():
                g_idx = eval_env.gen_idx[:, seat_c].clamp(min=0)
                g_ar = eval_env.army[eval_env.ar, g_idx].float()
                gen_def_sum += float((g_ar * act_alive.float()).sum().item())
                gen_def_cnt += int(act_alive.sum().item())

            if opp_mode == "heuristic":
                for p in range(N_FACTIONS):
                    if p == seat_c:
                        continue
                    actions[:, p] = heuristic_policy_gpu(eval_env, p, noise_scale=1.2 if (p % 2 == 0) else 2.0, style=p % 4)
            elif opp_mode == "tactical":
                for p in range(N_FACTIONS):
                    if p == seat_c:
                        continue
                    actions[:, p] = tactical_bot_gpu(eval_env, p, noise_scale=1.2, style=(p + w_idx) % 6)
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
    tot_cs = max(1, chain_cnt + switch_cnt)
    return {
        "win_pct": 100.0 * win_sum / denom,
        "lead_pct": 100.0 * lead_sum / denom,
        "trunc_pct": 100.0 * trunc_sum / denom,
        "avg_rank": rank_sum / denom,
        "avg_kills": kill_sum / denom,
        "avg_cities": city_sum / denom,
        "avg_len": len_sum / denom,
        "split_pct": 100.0 * split_cnt / max(1, mv_cnt),
        "sw_pct": 100.0 * switch_cnt / tot_cs,
        "gen_def": gen_def_sum / max(1, gen_def_cnt),
        "games": done_cnt,
    }


def sample_tact_modes(n: int, device: torch.device) -> torch.Tensor:
    """0: 8 cur (30%) | 1: 4 cur + 4 hist (30%) | 2: 4 cur + 2 hist + 2 tact (25%) | 3: 1 cur + 4 hist + 3 tact (15%)."""
    u = torch.rand((n,), device=device)
    modes = torch.full((n,), 3, dtype=torch.int8, device=device)
    modes = torch.where(u < 0.85, torch.full_like(modes, 2), modes)
    modes = torch.where(u < 0.60, torch.full_like(modes, 1), modes)
    modes = torch.where(u < 0.30, torch.full_like(modes, 0), modes)
    return modes


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--seed-ckpt", default="runs/ffa8_32_v2_2h/checkpoint.pt")
    parser.add_argument("--seed-best", default="runs/ffa8_32_v2_2h/best.pt")
    parser.add_argument("--out-dir", default="runs/ffa8_32_v3_tact_2h")
    parser.add_argument("--export-bin", default="runs/ffa8_32_v3_tact_2h/generals_ffa_fp16.bin")
    parser.add_argument("--hours", type=float, default=2.0)
    parser.add_argument("--distill-minutes", type=float, default=4.0)
    parser.add_argument("--num-envs", type=int, default=512)
    parser.add_argument("--eval-envs", type=int, default=256)
    parser.add_argument("--rollout-len", type=int, default=128)
    parser.add_argument("--minibatch", type=int, default=1024)
    parser.add_argument("--ppo-epochs", type=int, default=2)
    parser.add_argument("--map-bank", type=int, default=4096)
    parser.add_argument("--eval-games", type=int, default=256)
    parser.add_argument("--final-eval-games", type=int, default=512)
    parser.add_argument("--eval-interval-sec", type=float, default=600.0)
    parser.add_argument("--ckpt-interval-sec", type=float, default=300.0)
    parser.add_argument("--gamma", type=float, default=0.997)
    parser.add_argument("--lr-start", type=float, default=4.5e-5)
    parser.add_argument("--lr-end", type=float, default=8e-6)
    parser.add_argument("--ent-start", type=float, default=0.0012)
    parser.add_argument("--ent-end", type=float, default=0.0003)
    parser.add_argument("--pbrs-alpha-start", type=float, default=0.15)
    parser.add_argument("--pbrs-alpha-end", type=float, default=0.05)
    parser.add_argument("--army-w", type=float, default=0.55)
    parser.add_argument("--land-w", type=float, default=0.20)
    parser.add_argument("--city-w", type=float, default=0.25)
    parser.add_argument("--ema-decay", type=float, default=0.99)
    parser.add_argument("--target-kl", type=float, default=0.02)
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
    minibatch = STATIC_BS

    total_sec = args.hours * 3600.0
    distill_sec = args.distill_minutes * 60.0

    print(f"[init] Building 32x32 tactical sims (train={B}, eval={args.eval_envs}, bank={args.map_bank})...", flush=True)
    t_sim = time.monotonic()
    std_env = GeneralsGPUEnv(num_envs=B, device=device, bank_size=args.map_bank, seed=2026, curriculum="standard")
    eval_env = GeneralsGPUEnv(num_envs=args.eval_envs, device=device, bank_size=max(64, args.eval_envs), seed=77777, curriculum="standard")
    print(f"[init] Ready in {time.monotonic() - t_sim:.2f}s | total={total_sec/60:.1f}m | 5A_distill={distill_sec/60:.1f}m", flush=True)

    raw_model = GeneralsUNetV2().to(device)
    ema_model = copy.deepcopy(raw_model).to(device).eval()
    prev_best_model = copy.deepcopy(raw_model).to(device).eval()
    opp_model = copy.deepcopy(raw_model).to(device).eval()
    strong_opp_model = copy.deepcopy(raw_model).to(device).eval()

    # Load frozen v2 champion (69.09%) for KL anchor & vsPREV benchmark
    pb_ck = torch.load(args.seed_best, map_location="cpu", weights_only=False)
    prev_best_model.load_state_dict({k: v.to(device) for k, v in pb_ck["model"].items()})
    prev_best_model.eval()
    prev_best_win = float(pb_ck.get("win_pct", 69.09))
    print(f"[seed] Loaded frozen prev_best ({args.seed_best}) win={prev_best_win:.2f}%", flush=True)

    history_pool = []
    MAX_POOL = 24
    MAX_CKPT_POOL = 12
    phase = "5a" if distill_sec > 0.0 else "5b"
    elapsed_prev = 0.0
    distill_elapsed_prev = 0.0
    env_steps = 0
    updates = 0
    ppo_iter = 0
    best_score = -1.0
    best_heur_win = -1.0
    best_tact_win = -1.0
    best_tag = "prev_best"
    eval_counter = 0

    resume_target = ""
    if args.resume == "auto" and os.path.exists(ckpt_path):
        resume_target = ckpt_path
    elif args.resume and args.resume != "auto" and os.path.exists(args.resume):
        resume_target = args.resume

    if resume_target:
        print(f"[resume] Resuming tactical run from {resume_target}...", flush=True)
        ck = torch.load(resume_target, map_location="cpu", weights_only=False)
        raw_model.load_state_dict({k: v.to(device) for k, v in ck["model"].items()})
        if ck.get("ema") is not None:
            load_cpu_fp16_state_dict(ema_model, ck["ema"], device)
        else:
            load_snapshot_into(ema_model, raw_model)
        phase = str(ck.get("phase", "5b"))
        elapsed_prev = float(ck.get("elapsed_sec", 0.0))
        distill_elapsed_prev = float(ck.get("distill_elapsed_sec", 0.0))
        env_steps = int(ck.get("env_steps", 0))
        updates = int(ck.get("updates", 0))
        ppo_iter = int(ck.get("ppo_iter", 0))
        best_score = float(ck.get("best_score", -1.0))
        best_heur_win = float(ck.get("best_heur_win", -1.0))
        best_tact_win = float(ck.get("best_tact_win", -1.0))
        best_tag = str(ck.get("best_tag", "none"))
        history_pool = list(ck.get("history_pool", []))
        ppo_opt = torch.optim.AdamW(raw_model.parameters(), lr=args.lr_start, eps=1e-5, weight_decay=1e-4)
        if ck.get("ppo_opt") is not None:
            ppo_opt.load_state_dict(ck["ppo_opt"])
        print(
            f"[resume] phase={phase} t={elapsed_prev:.0f}s iter={ppo_iter} best_score={best_score:.2f} "
            f"(heur={best_heur_win:.1f}%, tact={best_tact_win:.1f}%, {best_tag}) pool={len(history_pool)}",
            flush=True,
        )
    else:
        print(f"[seed] Fresh tactical continuation from {args.seed_ckpt}...", flush=True)
        sd_ck = torch.load(args.seed_ckpt, map_location="cpu", weights_only=False)
        raw_model.load_state_dict({k: v.to(device) for k, v in pb_ck["model"].items()})
        load_snapshot_into(ema_model, raw_model)
        history_pool = list(sd_ck.get("history_pool", []))
        history_pool.append({
            "sd": pack_state_dict_cpu_fp16(prev_best_model),
            "win_pct": prev_best_win,
            "iter": 0,
            "tag": "V2_BEST",
        })
        env_steps = int(sd_ck.get("env_steps", 0))
        ppo_opt = torch.optim.AdamW(raw_model.parameters(), lr=args.lr_start, eps=1e-5, weight_decay=1e-4)
        print(f"[seed] Seeded from V2_BEST (prev_steps={env_steps:,}, pool={len(history_pool)})", flush=True)

    pol_params = count_policy_params(raw_model)
    print(f"[model] policy_params={pol_params:,} (~{pol_params * 2 / 1024 / 1024:.2f} MiB FP16)", flush=True)

    t_session_start = time.monotonic()

    def total_elapsed() -> float:
        return elapsed_prev + (time.monotonic() - t_session_start)

    def push_history(model_src: GeneralsUNetV2, score: float, tag: str) -> None:
        history_pool.append({
            "sd": pack_state_dict_cpu_fp16(model_src),
            "win_pct": float(score),
            "iter": ppo_iter,
            "tag": tag,
        })
        if len(history_pool) > MAX_POOL:
            by_str = sorted(range(len(history_pool)), key=lambda i: history_pool[i]["win_pct"], reverse=True)
            keep = set(by_str[:10])
            for i in range(len(history_pool) - 1, -1, -1):
                if len(keep) >= MAX_POOL:
                    break
                keep.add(i)
            history_pool[:] = [history_pool[i] for i in sorted(keep)]

    def refresh_opponents() -> None:
        if not history_pool:
            load_snapshot_into(opp_model, prev_best_model)
            load_snapshot_into(strong_opp_model, prev_best_model)
        else:
            idx_r = int(torch.randint(0, len(history_pool), (1,)).item())
            load_cpu_fp16_state_dict(opp_model, history_pool[idx_r]["sd"], device)
            top_sorted = sorted(history_pool, key=lambda e: e["win_pct"], reverse=True)[: min(5, len(history_pool))]
            idx_s = int(torch.randint(0, len(top_sorted), (1,)).item())
            load_cpu_fp16_state_dict(strong_opp_model, top_sorted[idx_s]["sd"], device)
        opp_model.eval()
        strong_opp_model.eval()

    def save_checkpoint(cur_phase: str, cur_distill_elapsed: float) -> None:
        ck_obj = {
            "phase": cur_phase,
            "elapsed_sec": total_elapsed(),
            "distill_elapsed_sec": cur_distill_elapsed,
            "env_steps": env_steps,
            "updates": updates,
            "ppo_iter": ppo_iter,
            "best_score": best_score,
            "best_heur_win": best_heur_win,
            "best_tact_win": best_tact_win,
            "best_tag": best_tag,
            "model": {k: v.detach().cpu() for k, v in raw_model.state_dict().items()},
            "ema": pack_state_dict_cpu_fp16(ema_model),
            "ppo_opt": ppo_opt.state_dict(),
            "history_pool": sorted(history_pool, key=lambda e: e["win_pct"], reverse=True)[:6]
            + history_pool[-max(0, MAX_CKPT_POOL - 6):]
            if len(history_pool) > MAX_CKPT_POOL
            else history_pool,
        }
        atomic_torch_save(ck_obj, ckpt_path)
        atomic_torch_save({"model": ck_obj["model"], "score": best_score, "ppo_iter": ppo_iter}, cur_path)
        atomic_torch_save({"model": {k: v.detach().cpu() for k, v in ema_model.state_dict().items()}, "score": best_score, "ppo_iter": ppo_iter}, ema_path)
        print(
            f"[ckpt] {cur_phase} saved -> {ckpt_path} (t={ck_obj['elapsed_sec']:.0f}s iter={ppo_iter} best={best_score:.2f} pool={len(history_pool)})",
            flush=True,
        )

    def maybe_update_best(model_src: GeneralsUNetV2, r_h: dict, r_t: dict, label: str) -> bool:
        nonlocal best_score, best_heur_win, best_tact_win, best_tag
        sc = 0.4 * float(r_h["win_pct"]) + 0.6 * float(r_t["win_pct"])
        if sc > best_score:
            best_score = sc
            best_heur_win = float(r_h["win_pct"])
            best_tact_win = float(r_t["win_pct"])
            best_tag = label
            sz = atomic_export_fp16(model_src, args.export_bin)
            atomic_torch_save(
                {
                    "model": {k: v.detach().cpu() for k, v in model_src.state_dict().items()},
                    "win_pct": best_heur_win,
                    "tact_win_pct": best_tact_win,
                    "score": best_score,
                    "tag": best_tag,
                    "env_steps": env_steps,
                    "ppo_iter": ppo_iter,
                },
                best_path,
            )
            print(
                f"[export] NEW BEST ({label}) score={best_score:.2f} (vsHEUR={best_heur_win:.2f}%, vsTACT={best_tact_win:.2f}%, "
                f"split={r_h['split_pct']:.2f}%) -> {args.export_bin} ({sz / 1024 / 1024:.3f} MiB)",
                flush=True,
            )
            return True
        return False

    def _fwd_policy_only(model):
        def fn(x):
            lg, _ = model(x, None)
            return lg
        return fn

    t_comp = time.monotonic()
    compiled_actor_train = torch.compile(raw_model, mode="default")
    compiled_actor_pol = torch.compile(_fwd_policy_only(raw_model), mode="default")
    compiled_prev_pol = torch.compile(_fwd_policy_only(prev_best_model), mode="default")
    compiled_opp_pol = torch.compile(_fwd_policy_only(opp_model), mode="default")
    compiled_strong_pol = torch.compile(_fwd_policy_only(strong_opp_model), mode="default")

    # Preallocate COMPRESSED rollout buffers in VRAM (~2.52 GiB)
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

    def _run_eval_suite(n_games: int, tag: str, force_vs_prev: bool = False) -> None:
        nonlocal eval_counter
        eval_counter += 1
        r_cur_h = eval_tactical_games(raw_model, eval_env, n_games=n_games, opp_mode="heuristic", temperature=0.25)
        r_cur_t = eval_tactical_games(raw_model, eval_env, n_games=n_games, opp_mode="tactical", temperature=0.25)
        r_ema_h = eval_tactical_games(ema_model, eval_env, n_games=n_games, opp_mode="heuristic", temperature=0.25)
        r_ema_t = eval_tactical_games(ema_model, eval_env, n_games=n_games, opp_mode="tactical", temperature=0.25)
        sc_cur = 0.4 * r_cur_h["win_pct"] + 0.6 * r_cur_t["win_pct"]
        sc_ema = 0.4 * r_ema_h["win_pct"] + 0.6 * r_ema_t["win_pct"]
        msg = (
            f"[EVAL-{tag}] t={total_elapsed():.0f}s iter={ppo_iter} N={r_cur_h['games']} | "
            f"CUR vsH={r_cur_h['win_pct']:.1f}%/rk={r_cur_h['avg_rank']:.2f} "
            f"vsT={r_cur_t['win_pct']:.1f}%/rk={r_cur_t['avg_rank']:.2f} "
            f"sp={r_cur_h['split_pct']:.2f}% sw={r_cur_h['sw_pct']:.1f}% gd={r_cur_h['gen_def']:.1f} tr={r_cur_h['trunc_pct']:.1f}% | "
            f"EMA vsH={r_ema_h['win_pct']:.1f}% vsT={r_ema_t['win_pct']:.1f}% sp={r_ema_h['split_pct']:.2f}%"
        )
        if force_vs_prev or (eval_counter % 2 == 0):
            p_cur = eval_tactical_games(raw_model, eval_env, n_games=min(512, n_games), opp_mode="model", opp_model=prev_best_model, temperature=0.25)
            p_ema = eval_tactical_games(ema_model, eval_env, n_games=min(512, n_games), opp_mode="model", opp_model=prev_best_model, temperature=0.25)
            msg += (
                f" | vsV2BEST CUR={p_cur['win_pct']:.1f}%/rk={p_cur['avg_rank']:.2f}/sp={p_cur['split_pct']:.1f}% "
                f"EMA={p_ema['win_pct']:.1f}%/rk={p_ema['avg_rank']:.2f}"
            )
            if p_cur["win_pct"] >= 16.0:
                push_history(raw_model, sc_cur, f"V3EXP_i{ppo_iter}")
        print(msg, flush=True)
        push_history(raw_model, sc_cur, f"V3CUR_i{ppo_iter}")
        if sc_ema >= sc_cur - 1.5:
            push_history(ema_model, sc_ema, f"V3EMA_i{ppo_iter}")
        maybe_update_best(raw_model, r_cur_h, r_cur_t, f"V3CUR_i{ppo_iter}")
        maybe_update_best(ema_model, r_ema_h, r_ema_t, f"V3EMA_i{ppo_iter}")

    # Baseline eval of untouched V2_BEST against new tactical bots!
    if elapsed_prev == 0.0 and not resume_target:
        r0_h = eval_tactical_games(prev_best_model, eval_env, n_games=args.eval_games, opp_mode="heuristic", temperature=0.25)
        r0_t = eval_tactical_games(prev_best_model, eval_env, n_games=args.eval_games, opp_mode="tactical", temperature=0.25)
        print(
            f"[BASELINE-V2] N={r0_h['games']} | vsHEUR={r0_h['win_pct']:.1f}%/rk={r0_h['avg_rank']:.2f} "
            f"vsTACT={r0_t['win_pct']:.1f}%/rk={r0_t['avg_rank']:.2f} | "
            f"sp={r0_h['split_pct']:.2f}% sw={r0_h['sw_pct']:.1f}% gd={r0_h['gen_def']:.1f} k={r0_t['avg_kills']:.2f}",
            flush=True,
        )
        maybe_update_best(prev_best_model, r0_h, r0_t, "V2_BEST")

    # =========================
    # PHASE 5A: Gentle Anchored Tactical Distillation (Half-Split + Lance Snipe + Defense)
    # =========================
    cur_distill_elapsed = distill_elapsed_prev
    last_ckpt_t = time.monotonic()

    if phase == "5a" and distill_elapsed_prev < distill_sec and not stop_requested[0]:
        rem_d = distill_sec - distill_elapsed_prev
        print(f"[5A-DISTILL] Awakening half-split, lance-pooling & defense (remaining {rem_d/60:.2f}m, BN frozen)...", flush=True)
        d_opt = torch.optim.AdamW(raw_model.parameters(), lr=3.5e-5, weight_decay=1e-4)
        set_ppo_train_mode(raw_model)  # Keep BN stats strictly frozen!
        std_env.reset_all()
        d_start = None
        d_steps = 0
        sp_ce_sum = 0.0
        kl_sum = 0.0
        sp_cnt_sum = 0

        while not stop_requested[0] and cur_distill_elapsed < distill_sec:
            # Train on seat 0 (style=3 half-split defender) + seat 1 (style=1 lance-gather sniper)
            ob0, _, vm0 = std_env.encode_obs(0, out_dtype=torch.bfloat16, need_priv=False)
            ob1, _, vm1 = std_env.encode_obs(1, out_dtype=torch.bfloat16, need_priv=False)
            actions = torch.empty((B, N_FACTIONS), dtype=torch.int64, device=device)
            # Mix styles cleanly across the 8 seats; rotate styles on seats 0, 1 periodically
            s0_style = 3 if (d_steps % 2 == 0) else 5
            s1_style = 1 if (d_steps % 3 == 0) else (4 if (d_steps % 3 == 1) else 2)
            actions[:, 0] = tactical_bot_gpu(std_env, 0, noise_scale=0.8, style=s0_style)
            actions[:, 1] = tactical_bot_gpu(std_env, 1, noise_scale=0.8, style=s1_style)
            for p in range(2, N_FACTIONS):
                actions[:, p] = tactical_bot_gpu(std_env, p, noise_scale=1.2, style=(p + d_steps) % 6)

            mb_obs = torch.cat((ob0, ob1), dim=0)
            mb_vm = torch.cat((vm0, vm1), dim=0)
            mb_tgt = torch.cat((actions[:, 0], actions[:, 1]), dim=0)
            mb_al = torch.cat((std_env.alive[:, 0], std_env.alive[:, 1]), dim=0)
            is_mv = (mb_tgt < NOOP_ACTION) & mb_al
            is_split_tgt = is_mv & (((mb_tgt.clamp(0, NOOP_ACTION - 1) // N_CELLS) & 1) == 1)

            with torch.no_grad():
                with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                    old_lg = compiled_prev_pol(mb_obs)
                old_lp = F.log_softmax(old_lg.float().masked_fill(~mb_vm, -1e9), dim=-1)

            d_opt.zero_grad(set_to_none=True)
            with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                logits = compiled_actor_pol(mb_obs)
                masked = logits.float().masked_fill(~mb_vm, -1e9)
                log_probs = F.log_softmax(masked, dim=-1)
                probs = log_probs.exp()
                # Anchor tightly to V2_BEST so we never forget the 69.09% base policy
                kl_anchor = (probs * (log_probs - old_lp)).sum(dim=-1).clamp(min=0.0)
                kl_loss = (kl_anchor * mb_al.float()).sum() / mb_al.float().sum().clamp(min=1.0)
                # Inject tactical CE gently: higher weight on half-split examples to wake dead channels!
                ce_all = F.cross_entropy(masked, mb_tgt, reduction="none")
                split_w = torch.where(is_split_tgt, torch.full_like(ce_all, 0.50), torch.where(is_mv, torch.full_like(ce_all, 0.04), torch.zeros_like(ce_all)))
                tact_ce = (ce_all * split_w).sum() / split_w.sum().clamp(min=1.0)
                loss = 1.0 * kl_loss + 0.35 * tact_ce

            if torch.isfinite(loss):
                loss.backward()
                gn = torch.nn.utils.clip_grad_norm_(raw_model.parameters(), 0.5)
                if torch.isfinite(gn):
                    d_opt.step()
                    updates += 1

            ev = std_env.step(actions)
            if ev["done"].any():
                std_env.reset_masked(ev["done"])
            env_steps += B
            d_steps += 1
            sp_ce_sum += float(tact_ce.item())
            kl_sum += float(kl_loss.item())
            sp_cnt_sum += int(is_split_tgt.sum().item())

            now = time.monotonic()
            if d_start is None:
                d_start = now
                print(f"[compile] First 5A step in {now - t_comp:.2f}s (kl={float(kl_loss.item()):.3f} tact_ce={float(tact_ce.item()):.3f} sp={int(is_split_tgt.sum().item())})", flush=True)
            else:
                cur_distill_elapsed = distill_elapsed_prev + (now - d_start)

            if d_steps % 100 == 0:
                print(
                    f"[5A-DISTILL] t={total_elapsed():.0f}s step={d_steps} kl={kl_sum/100:.4f} "
                    f"tact_ce={sp_ce_sum/100:.3f} sp_samples/step={sp_cnt_sum/100:.1f}",
                    flush=True,
                )
                sp_ce_sum = 0.0
                kl_sum = 0.0
                sp_cnt_sum = 0

        if stop_requested[0]:
            save_checkpoint("5a", cur_distill_elapsed)
            return

        load_snapshot_into(ema_model, raw_model)
        ema_model.eval()
        phase = "5b"
        _run_eval_suite(args.eval_games, "5A_END", force_vs_prev=True)
        save_checkpoint(phase, cur_distill_elapsed)
        last_ckpt_t = time.monotonic()

    # =========================
    # PHASE 5B: High-Intensity Tactical Self-Play PPO
    # =========================
    refresh_opponents()
    gamma = args.gamma
    gae_lambda = 0.95
    clip_coef = 0.2
    vf_coef = 0.5
    ppo_budget = max(60.0, total_sec - cur_distill_elapsed)
    last_eval_t = time.monotonic()
    t_ppo_run = None
    ppo_steady_steps = 0

    std_env.reset_all()
    prev_phi = std_env.potential(army_w=args.army_w, land_w=args.land_w, city_w=args.city_w)
    env_modes = sample_tact_modes(B, device)

    print(
        f"[5B-PPO] Starting tactical PPO (t={total_elapsed():.0f}s / {total_sec:.0f}s, "
        f"lr={args.lr_start}->{args.lr_end}, ent={args.ent_start}->{args.ent_end}, "
        f"alpha={args.pbrs_alpha_start}->{args.pbrs_alpha_end}, phi=({args.army_w},{args.land_w},{args.city_w}))",
        flush=True,
    )

    while not stop_requested[0] and total_elapsed() < total_sec:
        ppo_iter += 1
        te = total_elapsed()
        ppo_elapsed = max(0.0, te - cur_distill_elapsed)
        prog = min(1.0, ppo_elapsed / ppo_budget)
        cos_t = 0.5 * (1.0 + math.cos(math.pi * prog))
        lr_now = args.lr_start * cos_t + args.lr_end * (1.0 - cos_t)
        ent_coef = args.ent_start * (1.0 - prog) + args.ent_end * prog
        pbrs_alpha = args.pbrs_alpha_start * (1.0 - prog) + args.pbrs_alpha_end * prog
        for pg in ppo_opt.param_groups:
            pg["lr"] = lr_now

        raw_model.eval()
        with torch.no_grad():
            for t in range(T):
                snap = std_env.capture_snapshot()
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

                actions = torch.empty((B, N_FACTIONS), dtype=torch.int64, device=device)
                m0 = (env_modes == 0)  # 8 Cur
                m1 = (env_modes == 1)  # 4 Cur + 4 Hist
                m2 = (env_modes == 2)  # 4 Cur + 2 Hist + 2 Tact
                m3 = (env_modes == 3)  # 1 Cur + 4 Hist + 3 Tact

                for pair_idx in range(4):
                    s0, s1 = pair_idx * 2, pair_idx * 2 + 1
                    ob0, pv0, vm0 = std_env.encode_obs(s0, out_dtype=torch.bfloat16, need_priv=True)
                    ob1, pv1, vm1 = std_env.encode_obs(s1, out_dtype=torch.bfloat16, need_priv=True)
                    ob_p = torch.cat((ob0, ob1), dim=0)
                    pv_p = torch.cat((pv0, pv1), dim=0)
                    vm_p = torch.cat((vm0, vm1), dim=0)

                    with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                        lg_cur, v_cur = compiled_actor_train(ob_p, pv_p)
                    a_cur, lp_cur = masked_sample(lg_cur, vm_p, temperature=1.0)
                    a0, a1 = a_cur[:B], a_cur[B:]
                    lp0, lp1 = lp_cur[:B], lp_cur[B:]
                    v0, v1 = v_cur[:B].float(), v_cur[B:].float()

                    if pair_idx == 0:
                        # s0 always Cur; s1 is Strong Hist in m3
                        if m3.any():
                            with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                                lg_s = compiled_strong_pol(ob_p)
                            as_, _ = masked_sample(lg_s, vm_p, temperature=0.35)
                            a1 = torch.where(m3, as_[B:], a1)
                        b_is_learn[t, :, s0] = True
                        b_is_learn[t, :, s1] = ~m3
                    elif pair_idx == 1:
                        # s2,s3 Cur in m0,m1,m2; Strong Hist in m3
                        if m3.any():
                            with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                                lg_s = compiled_strong_pol(ob_p)
                            as_, _ = masked_sample(lg_s, vm_p, temperature=0.35)
                            a0 = torch.where(m3, as_[:B], a0)
                            a1 = torch.where(m3, as_[B:], a1)
                        b_is_learn[t, :, s0] = ~m3
                        b_is_learn[t, :, s1] = ~m3
                    elif pair_idx == 2:
                        # s4: Cur(m0), Hist(m1,m2), StrongHist(m3)
                        # s5: Cur(m0), Hist(m1,m2), Tact(m3)
                        if (m1 | m2).any():
                            with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                                lg_h = compiled_opp_pol(ob_p)
                            ah, _ = masked_sample(lg_h, vm_p, temperature=0.40)
                            mh = m1 | m2
                            a0 = torch.where(mh, ah[:B], a0)
                            a1 = torch.where(mh, ah[B:], a1)
                        if m3.any():
                            with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                                lg_s = compiled_strong_pol(ob_p)
                            as_, _ = masked_sample(lg_s, vm_p, temperature=0.35)
                            a0 = torch.where(m3, as_[:B], a0)
                            t5 = tactical_bot_gpu(std_env, 5, noise_scale=1.1, style=(ppo_iter + 1) % 6)
                            a1 = torch.where(m3, t5, a1)
                        b_is_learn[t, :, s0] = m0
                        b_is_learn[t, :, s1] = m0
                    else:
                        # s6,s7: Cur(m0), Hist(m1), Tact(m2,m3)
                        if m1.any():
                            with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                                lg_h = compiled_opp_pol(ob_p)
                            ah, _ = masked_sample(lg_h, vm_p, temperature=0.40)
                            a0 = torch.where(m1, ah[:B], a0)
                            a1 = torch.where(m1, ah[B:], a1)
                        if (m2 | m3).any():
                            mt = m2 | m3
                            # Rotate styles across all 6 high-Elo specialists!
                            t6 = tactical_bot_gpu(std_env, 6, noise_scale=1.1, style=(ppo_iter + 0) % 6)
                            t7 = tactical_bot_gpu(std_env, 7, noise_scale=1.1, style=(ppo_iter + 3) % 6)
                            a0 = torch.where(mt, t6, a0)
                            a1 = torch.where(mt, t7, a1)
                        b_is_learn[t, :, s0] = m0
                        b_is_learn[t, :, s1] = m0

                    actions[:, s0] = a0
                    actions[:, s1] = a1
                    b_act[t, :, s0] = a0
                    b_act[t, :, s1] = a1
                    b_lp[t, :, s0] = lp0
                    b_lp[t, :, s1] = lp1
                    b_val[t, :, s0] = v0
                    b_val[t, :, s1] = v1

                al_pre = snap["alive"]
                ev = std_env.step(actions)
                env_steps += B

                cur_phi = std_env.potential(army_w=args.army_w, land_w=args.land_w, city_w=args.city_w)
                died = ev["died"]
                won = ev["won"]
                terminated = ev["terminated"]
                truncated = ev["truncated"]
                done_e = ev["done"]

                seat_term = terminated[:, None] | died
                seat_trunc = (~seat_term) & truncated[:, None]
                r_pbrs = pbrs_alpha * (gamma * cur_phi * (~seat_term).float() - prev_phi)
                rew = (won.float() + r_pbrs) * al_pre.float()

                b_rew[t] = rew
                b_term[t] = seat_term
                b_trunc[t] = seat_trunc

                if done_e.any():
                    std_env.reset_masked(done_e)
                    env_modes[done_e] = sample_tact_modes(int(done_e.sum().item()), device)
                    prev_phi = std_env.potential(army_w=args.army_w, land_w=args.land_w, city_w=args.city_w)
                else:
                    prev_phi = cur_phi

            next_val = torch.empty((B, N_FACTIONS), dtype=torch.float32, device=device)
            for pair_idx in range(4):
                s0, s1 = pair_idx * 2, pair_idx * 2 + 1
                ob0, pv0, _ = std_env.encode_obs(s0, out_dtype=torch.bfloat16, need_priv=True)
                ob1, pv1, _ = std_env.encode_obs(s1, out_dtype=torch.bfloat16, need_priv=True)
                with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                    _, nv = compiled_actor_train(torch.cat((ob0, ob1), dim=0), torch.cat((pv0, pv1), dim=0))
                next_val[:, s0] = nv[:B].float()
                next_val[:, s1] = nv[B:].float()

            gae = torch.zeros((B, N_FACTIONS), dtype=torch.float32, device=device)
            for t in range(T - 1, -1, -1):
                non_term = (~b_term[t]).float()
                cont = (~(b_term[t] | b_trunc[t])).float()
                nv = next_val if t == T - 1 else b_val[t + 1]
                delta = b_rew[t] + gamma * nv * non_term - b_val[t]
                gae = delta + gamma * gae_lambda * cont * gae
                b_adv[t] = gae * (b_alive_env[t] & b_is_learn[t]).float()
            b_ret.copy_(b_adv + b_val)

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
        bs_stride = B * N_FACTIONS
        max_mbs_per_ep = max(1, min(128, n_valid // minibatch))

        set_ppo_train_mode(raw_model)
        pg_sum, vf_sum, ent_sum, kl_sum, sp_live_sum, mb_cnt = 0.0, 0.0, 0.0, 0.0, 0.0, 0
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

                mb_obs, mb_priv, mb_vm = std_env.encode_from_batch(
                    b_tt[t_idx, b_idx], b_ow[t_idx, b_idx], b_ar[t_idx, b_idx],
                    b_p1[t_idx, b_idx], b_p3[t_idx, b_idx], b_alive_env[t_idx, b_idx],
                    b_fa[t_idx, b_idx], b_fl[t_idx, b_idx], b_ht[t_idx, b_idx],
                    b_lf[t_idx, b_idx, s_idx], b_lt[t_idx, b_idx, s_idx],
                    b_mf[t_idx, b_idx, s_idx], b_mo[t_idx, b_idx, s_idx],
                    b_ma[t_idx, b_idx, s_idx], b_mg[t_idx, b_idx, s_idx],
                    s_idx, out_dtype=torch.bfloat16, need_priv=True, need_mask=True,
                )
                mb_act = act_flat[bi]
                mb_old_lp = lp_flat[bi]
                mb_adv = (adv_flat_all[bi] - a_mean) / a_std
                mb_ret = ret_flat[bi]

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
                    surr1 = ratio * mb_adv
                    surr2 = ratio.clamp(1.0 - clip_coef, 1.0 + clip_coef) * mb_adv
                    pg_loss = -torch.min(surr1, surr2).mean()
                    v_loss = 0.5 * F.smooth_l1_loss(vals.float(), mb_ret, beta=0.5)
                    loss = pg_loss + vf_coef * v_loss - ent_coef * ent

                if not torch.isfinite(loss):
                    ppo_opt.zero_grad(set_to_none=True)
                    continue
                loss.backward()
                gn = torch.nn.utils.clip_grad_norm_(raw_model.parameters(), args.max_grad_norm)
                if not torch.isfinite(gn):
                    ppo_opt.zero_grad(set_to_none=True)
                    continue
                ppo_opt.step()
                updates += 1

                kl_v = float(approx_kl.item())
                pg_sum += float(pg_loss.item())
                vf_sum += float(v_loss.item())
                ent_sum += float(ent.item())
                kl_sum += kl_v
                sp_live_sum += float(((mb_act < NOOP_ACTION) & (((mb_act // N_CELLS) & 1) == 1)).float().mean().item())
                mb_cnt += 1
                ep_kl_sum += kl_v
                ep_mb += 1

            if ep_mb > 0 and (ep_kl_sum / ep_mb) > args.target_kl:
                early_stop = True
                break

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
                f"[5B-PPO] t={total_elapsed():.0f}s iter={ppo_iter} upd={updates} env_s={steady_s:.0f} "
                f"n={n_valid} pg={pg_sum/d:.4f} vf={vf_sum/d:.4f} ent={ent_sum/d:.3f} "
                f"kl={kl_sum/d:.4f} sp={100.0*sp_live_sum/d:.2f}% es={int(early_stop)} "
                f"lr={lr_now:.2e} a={pbrs_alpha:.2f} vram={vram:.0f}MiB peak={peak:.0f}MiB ram={rss:.0f}MiB cache={cache:.2f}GiB",
                flush=True,
            )

        if (now - last_eval_t) >= args.eval_interval_sec:
            last_eval_t = now
            _run_eval_suite(args.eval_games, "5B")

        if (now - last_ckpt_t) >= args.ckpt_interval_sec:
            save_checkpoint("5b", cur_distill_elapsed)
            last_ckpt_t = now

    save_checkpoint("5b", cur_distill_elapsed)
    if not stop_requested[0]:
        _run_eval_suite(args.final_eval_games, "FINAL", force_vs_prev=True)
    print(
        f"[DONE] elapsed={total_elapsed():.1f}s iter={ppo_iter} best_score={best_score:.2f} "
        f"(vsHEUR={best_heur_win:.2f}%, vsTACT={best_tact_win:.2f}%, {best_tag}) stopped={int(stop_requested[0])}",
        flush=True,
    )


if __name__ == "__main__":
    main()
