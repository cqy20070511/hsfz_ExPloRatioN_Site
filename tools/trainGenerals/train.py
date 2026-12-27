#!/usr/bin/env python3
"""VRAM-resident, torch.compile-accelerated BC + PPO self-play trainer for Generals.io 24x24 6-FFA."""

import argparse
import copy
import math
import os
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
    N_FACTIONS,
    N_ACTIONS,
    OBS_CHANNELS,
    heuristic_policy_gpu,
)
from model import GeneralsUNet, count_policy_params, export_fp16_bin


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


def masked_sample(logits: torch.Tensor, valid_mask: torch.Tensor, temperature: float = 1.0):
    masked = logits.float().masked_fill(~valid_mask, -1e9)
    if temperature != 1.0:
        masked = masked / max(temperature, 1e-4)
    log_probs = F.log_softmax(masked, dim=-1)
    probs = log_probs.exp()
    action = torch.multinomial(probs, 1).squeeze(-1)
    chosen_lp = log_probs.gather(1, action.unsqueeze(-1)).squeeze(-1)
    return action, chosen_lp


def load_snapshot_into(dst: GeneralsUNet, src: GeneralsUNet) -> None:
    with torch.no_grad():
        for pd, ps in zip(dst.parameters(), src.parameters()):
            pd.copy_(ps)
        for bd, bs in zip(dst.buffers(), src.buffers()):
            bd.copy_(bs)


@torch.no_grad()
def evaluate_vs_heuristic(policy_model: GeneralsUNet, eval_env: GeneralsGPUEnv, temperature: float = 0.25):
    was_train = policy_model.training
    policy_model.eval()
    eval_env.reset_all(deterministic_offset=0)
    B = eval_env.B
    finished = torch.zeros((B,), dtype=torch.bool, device=eval_env.device)
    win_sum = 0.0
    rank_sum = 0.0
    kill_sum = 0.0
    city_sum = 0.0
    done_cnt = 0

    for _ in range(800):
        obs0, vm0 = eval_env.encode_obs(0, out_dtype=torch.bfloat16)
        with torch.amp.autocast("cuda", dtype=torch.bfloat16):
            logits0, _ = policy_model(obs0)
        act0, _ = masked_sample(logits0, vm0, temperature=temperature)
        actions = torch.empty((B, N_FACTIONS), dtype=torch.int64, device=eval_env.device)
        actions[:, 0] = act0
        for p in range(1, N_FACTIONS):
            actions[:, p] = heuristic_policy_gpu(eval_env, p, noise_scale=1.5)
        ev = eval_env.step(actions)
        kill_sum += float((ev["kills"][:, 0] * (~finished).float()).sum().item())
        city_sum += float((ev["city_caps"][:, 0] * (~finished).float()).sum().item())
        seat0_dead = ~eval_env.alive[:, 0]
        newly_done = (ev["done"] | seat0_dead) & (~finished)
        if newly_done.any():
            win_sum += float(ev["won"][newly_done, 0].float().sum().item())
            # Use elim_rank when seat 0 died early; use ev["ranks"] when whole env finished
            final_r = torch.where(ev["done"][newly_done], ev["ranks"][newly_done, 0], eval_env.elim_rank[newly_done, 0])
            rank_sum += float(final_r.float().sum().item())
            done_cnt += int(newly_done.sum().item())
            finished |= newly_done
            if finished.all():
                break

    if was_train:
        policy_model.train()
    denom = max(1, done_cnt)
    return {
        "win_pct": 100.0 * win_sum / denom,
        "avg_rank": rank_sum / denom,
        "avg_kills": kill_sum / denom,
        "avg_cities": city_sum / denom,
        "games": done_cnt,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--hours", type=float, default=2.0)
    parser.add_argument("--bc-minutes", type=float, default=8.0)
    parser.add_argument("--num-envs", type=int, default=512)
    parser.add_argument("--eval-envs", type=int, default=64)
    parser.add_argument("--rollout-len", type=int, default=64)
    parser.add_argument("--minibatch", type=int, default=1024)
    parser.add_argument("--ppo-epochs", type=int, default=3)
    parser.add_argument("--eval-interval-sec", type=float, default=300.0)
    parser.add_argument("--out-dir", default=".cache/generals_train")
    parser.add_argument("--export-bin", default="godot/assets/models/generals_ffa_fp16.bin")
    parser.add_argument("--resume", default="")
    args = parser.parse_args()

    os.makedirs(args.out_dir, exist_ok=True)
    device = torch.device("cuda")
    torch.set_float32_matmul_precision("high")
    torch.backends.cudnn.benchmark = True

    B = args.num_envs
    T = args.rollout_len
    N_TRAJ = 2 * B  # Learn on seats 0 and 1 simultaneously
    total_sec = args.hours * 3600.0
    bc_sec = args.bc_minutes * 60.0
    t_start = time.monotonic()

    print(f"[init] Building {B}-env GPU simulator + 1024-map bank...")
    env = GeneralsGPUEnv(num_envs=B, device=device, bank_size=1024, seed=42)
    eval_env = GeneralsGPUEnv(num_envs=args.eval_envs, device=device, bank_size=128, seed=9999)

    raw_model = GeneralsUNet().to(device)
    if args.resume and os.path.exists(args.resume):
        ckpt = torch.load(args.resume, map_location=device, weights_only=False)
        raw_model.load_state_dict(ckpt["model"])
        print(f"[resume] Loaded {args.resume}")

    pol_params = count_policy_params(raw_model)
    print(f"[model] policy_params={pol_params:,} (~{pol_params * 2 / 1024 / 1024:.2f} MiB FP16)")

    # Compile forward with default mode (Triton fusion, zero CUDA graph aliasing issues)
    t_comp = time.monotonic()
    compiled_fwd = torch.compile(raw_model, mode="default")

    # Separate eval/opponent runner in pure eval mode + FP16 snapshot pool in VRAM
    opp_model = copy.deepcopy(raw_model).to(device).eval()
    compiled_opp = torch.compile(opp_model, mode="default")
    snapshot_pool = []  # list of CPU-free GPU state dicts in bfloat16/fp16
    MAX_POOL = 16

    def push_snapshot():
        snap = {k: v.detach().clone() for k, v in raw_model.state_dict().items()}
        snapshot_pool.append(snap)
        if len(snapshot_pool) > MAX_POOL:
            snapshot_pool.pop(0)

    def refresh_opp_from_pool():
        if snapshot_pool:
            pick = snapshot_pool[int(torch.randint(0, len(snapshot_pool), (1,)).item())]
            opp_model.load_state_dict(pick)
        else:
            load_snapshot_into(opp_model, raw_model)
        opp_model.eval()

    # Preallocated fixed-size VRAM rollout buffer (ZERO disk I/O, minimal RAM)
    obs_buf = torch.empty((T, N_TRAJ, OBS_CHANNELS, H, W), dtype=torch.bfloat16, device=device)
    mask_buf = torch.empty((T, N_TRAJ, N_ACTIONS), dtype=torch.bool, device=device)
    act_buf = torch.empty((T, N_TRAJ), dtype=torch.int64, device=device)
    lp_buf = torch.empty((T, N_TRAJ), dtype=torch.float32, device=device)
    val_buf = torch.empty((T, N_TRAJ), dtype=torch.float32, device=device)
    rew_buf = torch.empty((T, N_TRAJ), dtype=torch.float32, device=device)
    done_buf = torch.empty((T, N_TRAJ), dtype=torch.bool, device=device)
    alive_buf = torch.empty((T, N_TRAJ), dtype=torch.bool, device=device)

    buf_gib = (
        obs_buf.numel() * 2
        + mask_buf.numel()
        + act_buf.numel() * 8
        + (lp_buf.numel() + val_buf.numel() + rew_buf.numel()) * 4
        + done_buf.numel()
        + alive_buf.numel()
    ) / (1024.0 ** 3)
    print(f"[vram] Preallocated rollout buffer: {buf_gib:.3f} GiB (T={T}, N_traj={N_TRAJ})")

    def bc_step_fn(obs_b, mask_b, target_b, opt):
        opt.zero_grad(set_to_none=True)
        with torch.amp.autocast("cuda", dtype=torch.bfloat16):
            logits, _ = compiled_fwd(obs_b)
            logits = logits.float().masked_fill(~mask_b, -1e9)
            loss = F.cross_entropy(logits, target_b)
        loss.backward()
        torch.nn.utils.clip_grad_norm_(raw_model.parameters(), 1.0)
        opt.step()
        return loss

    # =========================
    # STAGE 1: Online BC Warmstart
    # =========================
    best_win = -1.0
    env_steps = 0
    updates = 0
    last_eval_t = time.monotonic()
    last_save_t = time.monotonic()

    if bc_sec > 0.0 and not args.resume:
        print(f"[BC] Starting online behavioral cloning warmstart for {args.bc_minutes:.2f} min...")
        bc_opt = torch.optim.AdamW(raw_model.parameters(), lr=1e-3, weight_decay=1e-4)
        bc_end = float("inf")
        t_bc_post_compile = None
        bc_steps = 0
        bc_env_steps = 0
        raw_model.train()
        while time.monotonic() < bc_end:
            # Step full B envs with teacher, train on seats 0 & 1 (unified batch=2*B=1024)
            obs0, vm0 = env.encode_obs(0, out_dtype=torch.bfloat16)
            obs1, vm1 = env.encode_obs(1, out_dtype=torch.bfloat16)
            actions = torch.empty((B, N_FACTIONS), dtype=torch.int64, device=device)
            for p in range(N_FACTIONS):
                actions[:, p] = heuristic_policy_gpu(env, p, noise_scale=1.5)
            mb_obs = torch.cat((obs0, obs1), dim=0)
            mb_vm = torch.cat((vm0, vm1), dim=0)
            mb_tgt = torch.cat((actions[:, 0], actions[:, 1]), dim=0)
            loss = bc_step_fn(mb_obs, mb_vm, mb_tgt, bc_opt)
            ev = env.step(actions)
            if ev["done"].any():
                env.reset_masked(ev["done"])
            env_steps += B
            bc_steps += 1
            updates += 1
            if bc_steps == 1:
                now_c = time.monotonic()
                bc_end = now_c + bc_sec
                t_bc_post_compile = now_c
                print(f"[compile] First compiled BC step (batch={2*B}) finished in {now_c - t_comp:.2f}s (loss={float(loss.item()):.4f})", flush=True)
            else:
                bc_env_steps += B
            if bc_steps % 200 == 0:
                elapsed = time.monotonic() - t_start
                steady_dt = max(time.monotonic() - t_bc_post_compile, 1e-3)
                rss_mib, cache_gib = get_ram_and_page_cache()
                vram_mib = torch.cuda.memory_allocated() / (1024.0 * 1024.0)
                peak_mib = torch.cuda.max_memory_allocated() / (1024.0 * 1024.0)
                print(
                    f"[BC] t={elapsed:.0f}s step={bc_steps} env_s={bc_env_steps/steady_dt:.0f} "
                    f"loss={float(loss.item()):.4f} vram={vram_mib:.0f}MiB peak={peak_mib:.0f}MiB "
                    f"ram={rss_mib:.0f}MiB cache={cache_gib:.2f}GiB",
                    flush=True,
                )

        eval_res = evaluate_vs_heuristic(raw_model, eval_env)
        rss_mib, cache_gib = get_ram_and_page_cache()
        vram_mib = torch.cuda.memory_allocated() / (1024.0 * 1024.0)
        peak_mib = torch.cuda.max_memory_allocated() / (1024.0 * 1024.0)
        print(
            f"[BC-END] t={time.monotonic()-t_start:.0f}s steps={bc_steps} eval_win={eval_res['win_pct']:.1f}% "
            f"rank={eval_res['avg_rank']:.2f} kills={eval_res['avg_kills']:.2f} cities={eval_res['avg_cities']:.2f} "
            f"vram={vram_mib:.0f}MiB peak={peak_mib:.0f}MiB ram={rss_mib:.0f}MiB cache={cache_gib:.2f}GiB",
            flush=True,
        )
        best_win = eval_res["win_pct"]
        sz = export_fp16_bin(raw_model, args.export_bin)
        torch.save({"model": raw_model.state_dict(), "win_pct": best_win, "env_steps": env_steps}, os.path.join(args.out_dir, "best.pt"))
        print(f"[export] Saved initial best -> {args.export_bin} ({sz/1024/1024:.3f} MiB)", flush=True)
        push_snapshot()
        refresh_opp_from_pool()
        last_eval_t = time.monotonic()

    # =========================
    # STAGE 2: PPO Self-Play + Historical Pool
    # =========================
    ppo_opt = torch.optim.AdamW(raw_model.parameters(), lr=3e-4, eps=1e-5, weight_decay=1e-4)
    gamma = 0.995
    gae_lambda = 0.95
    clip_eps = 0.2
    vf_coef = 0.5
    ppo_start = time.monotonic()
    ppo_budget = max(10.0, total_sec - (ppo_start - t_start))
    ppo_iter = 0
    t_ppo_run = None
    ppo_steady_steps = 0
    env.reset_all()
    prev_phi = env.potential()
    last_pool_push = time.monotonic()

    print(f"[PPO] Starting self-play PPO for {ppo_budget/60.0:.1f} min...", flush=True)
    while (time.monotonic() - t_start) < total_sec:
        ppo_iter += 1
        prog = min(1.0, (time.monotonic() - ppo_start) / ppo_budget)
        lr_now = 3e-4 * 0.5 * (1.0 + math.cos(math.pi * prog)) + 5e-5 * (1.0 - 0.5 * (1.0 + math.cos(math.pi * prog)))
        ent_coef = 0.012 * (1.0 - prog) + 0.003 * prog
        for pg in ppo_opt.param_groups:
            pg["lr"] = lr_now

        # Collect T rollout steps with seats 0 & 1 learning
        raw_model.eval()
        with torch.no_grad():
            for t in range(T):
                obs0, vm0 = env.encode_obs(0, out_dtype=torch.bfloat16)
                obs1, vm1 = env.encode_obs(1, out_dtype=torch.bfloat16)
                obs_pair = torch.cat((obs0, obs1), dim=0)
                vm_pair = torch.cat((vm0, vm1), dim=0)
                al_pair = torch.cat((env.alive[:, 0], env.alive[:, 1]), dim=0)

                with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                    logits_pair, val_pair = compiled_fwd(obs_pair)
                act_pair, lp_pair = masked_sample(logits_pair, vm_pair, temperature=1.0)

                actions = torch.empty((B, N_FACTIONS), dtype=torch.int64, device=device)
                actions[:, 0] = act_pair[:B]
                actions[:, 1] = act_pair[B:]

                # Seats 2..5 batched in pairs of 2*B (=1024) to unify compiled_opp shape
                obs2, vm2 = env.encode_obs(2, out_dtype=torch.bfloat16)
                obs3, vm3 = env.encode_obs(3, out_dtype=torch.bfloat16)
                with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                    lp23, _ = compiled_opp(torch.cat((obs2, obs3), dim=0))
                a23, _ = masked_sample(lp23, torch.cat((vm2, vm3), dim=0), temperature=0.5)
                actions[:, 2] = a23[:B]
                actions[:, 3] = a23[B:]

                obs4, vm4 = env.encode_obs(4, out_dtype=torch.bfloat16)
                obs5, vm5 = env.encode_obs(5, out_dtype=torch.bfloat16)
                with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                    lp45, _ = compiled_opp(torch.cat((obs4, obs5), dim=0))
                a45, _ = masked_sample(lp45, torch.cat((vm4, vm5), dim=0), temperature=0.5)
                actions[:, 4] = a45[:B]
                if (ppo_iter % 2) == 0:
                    actions[:, 5] = heuristic_policy_gpu(env, 5, noise_scale=2.0)
                else:
                    actions[:, 5] = a45[B:]

                ev = env.step(actions)
                env_steps += B

                cur_phi = ev["phi"]
                done_e = ev["done"]
                done_pair = torch.cat((done_e, done_e), dim=0)
                k_pair = torch.cat((ev["kills"][:, 0], ev["kills"][:, 1]), dim=0)
                c_pair = torch.cat((ev["city_caps"][:, 0], ev["city_caps"][:, 1]), dim=0)
                d_pair = torch.cat((ev["died"][:, 0], ev["died"][:, 1]), dim=0)
                w_pair = torch.cat((ev["won"][:, 0], ev["won"][:, 1]), dim=0)
                p_prev = torch.cat((prev_phi[:, 0], prev_phi[:, 1]), dim=0)
                p_cur = torch.cat((cur_phi[:, 0], cur_phi[:, 1]), dim=0)
                r_shape = torch.where(done_pair | d_pair, torch.zeros_like(p_cur), gamma * p_cur - p_prev)
                rew = (
                    r_shape
                    + 0.60 * k_pair
                    + 0.15 * c_pair
                    + 3.0 * w_pair.float()
                    - 1.5 * d_pair.float()
                ) * al_pair.float()

                obs_buf[t] = obs_pair
                mask_buf[t] = vm_pair
                act_buf[t] = act_pair
                lp_buf[t] = lp_pair
                val_buf[t] = val_pair.float()
                rew_buf[t] = rew
                done_buf[t] = done_pair | d_pair
                alive_buf[t] = al_pair

                if done_e.any():
                    env.reset_masked(done_e)
                    prev_phi = env.potential()
                else:
                    prev_phi = cur_phi

            # Bootstrap value
            obs0_n, _ = env.encode_obs(0, out_dtype=torch.bfloat16)
            obs1_n, _ = env.encode_obs(1, out_dtype=torch.bfloat16)
            with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                _, next_val = compiled_fwd(torch.cat((obs0_n, obs1_n), dim=0))
            next_val = next_val.float()

            # Compute GAE strictly in VRAM
            adv_buf = torch.zeros_like(rew_buf)
            gae = torch.zeros((N_TRAJ,), dtype=torch.float32, device=device)
            for t in range(T - 1, -1, -1):
                non_term = (~done_buf[t]).float()
                nv = next_val if t == T - 1 else val_buf[t + 1]
                delta = rew_buf[t] + gamma * nv * non_term - val_buf[t]
                gae = delta + gamma * gae_lambda * non_term * gae
                adv_buf[t] = gae * alive_buf[t].float()
            ret_buf = adv_buf + val_buf

        # Flatten valid alive transitions
        valid_flat = alive_buf.reshape(-1)
        flat_obs = obs_buf.reshape(-1, OBS_CHANNELS, H, W)
        flat_mask = mask_buf.reshape(-1, N_ACTIONS)
        flat_act = act_buf.reshape(-1)
        flat_lp = lp_buf.reshape(-1)
        flat_adv = adv_buf.reshape(-1)
        flat_ret = ret_buf.reshape(-1)

        alive_idx = valid_flat.nonzero(as_tuple=False).squeeze(-1)
        n_alive = int(alive_idx.numel())
        if n_alive < 256:
            continue

        a_sel = flat_adv[alive_idx]
        a_mean = a_sel.mean()
        a_std = a_sel.std().clamp(min=1e-5)

        raw_model.train()
        mb = min(args.minibatch, n_alive)
        pg_sum, vf_sum, ent_sum, mb_cnt = 0.0, 0.0, 0.0, 0
        for _ep in range(args.ppo_epochs):
            perm = alive_idx[torch.randperm(n_alive, device=device)]
            for s in range(0, n_alive - mb + 1, mb):
                bi = perm[s : s + mb]
                b_obs = flat_obs[bi]
                b_mask = flat_mask[bi]
                b_act = flat_act[bi]
                b_old_lp = flat_lp[bi]
                b_adv = (flat_adv[bi] - a_mean) / a_std
                b_ret = flat_ret[bi]

                ppo_opt.zero_grad(set_to_none=True)
                with torch.amp.autocast("cuda", dtype=torch.bfloat16):
                    logits, vals = compiled_fwd(b_obs)
                    masked = logits.float().masked_fill(~b_mask, -1e9)
                    log_probs = F.log_softmax(masked, dim=-1)
                    probs = log_probs.exp()
                    new_lp = log_probs.gather(1, b_act.unsqueeze(-1)).squeeze(-1)
                    ent = -(probs * log_probs.clamp(min=-1e4)).sum(dim=-1).mean()
                    ratio = (new_lp - b_old_lp).clamp(-10.0, 10.0).exp()
                    surr1 = ratio * b_adv
                    surr2 = ratio.clamp(1.0 - clip_eps, 1.0 + clip_eps) * b_adv
                    pg_loss = -torch.min(surr1, surr2).mean()
                    v_loss = 0.5 * ((vals.float() - b_ret) ** 2).mean()
                    loss = pg_loss + vf_coef * v_loss - ent_coef * ent

                loss.backward()
                torch.nn.utils.clip_grad_norm_(raw_model.parameters(), 1.0)
                ppo_opt.step()
                updates += 1
                pg_sum += float(pg_loss.item())
                vf_sum += float(v_loss.item())
                ent_sum += float(ent.item())
                mb_cnt += 1

        now = time.monotonic()
        if ppo_iter == 1:
            t_ppo_run = now
        else:
            ppo_steady_steps += T * B
        if (now - last_pool_push) >= 180.0:
            push_snapshot()
            refresh_opp_from_pool()
            last_pool_push = now
        elif (ppo_iter % 4) == 0:
            refresh_opp_from_pool()

        if (now - last_eval_t) >= args.eval_interval_sec or ppo_iter == 1:
            last_eval_t = now
            eval_res = evaluate_vs_heuristic(raw_model, eval_env)
            elapsed = now - t_start
            steady_s = (ppo_steady_steps / max(now - t_ppo_run, 1e-3)) if (t_ppo_run is not None and ppo_iter > 1) else 0.0
            rss_mib, cache_gib = get_ram_and_page_cache()
            vram_mib = torch.cuda.memory_allocated() / (1024.0 * 1024.0)
            peak_mib = torch.cuda.max_memory_allocated() / (1024.0 * 1024.0)
            denom = max(1, mb_cnt)
            print(
                f"[PPO] t={elapsed:.0f}s iter={ppo_iter} upd={updates} env_s={steady_s:.0f} "
                f"eval_win={eval_res['win_pct']:.1f}% rank={eval_res['avg_rank']:.2f} "
                f"kills={eval_res['avg_kills']:.2f} cities={eval_res['avg_cities']:.2f} "
                f"pg={pg_sum/denom:.4f} vf={vf_sum/denom:.4f} ent={ent_sum/denom:.3f} "
                f"lr={lr_now:.2e} vram={vram_mib:.0f}MiB peak={peak_mib:.0f}MiB ram={rss_mib:.0f}MiB cache={cache_gib:.2f}GiB",
                flush=True,
            )
            if eval_res["win_pct"] >= best_win:
                best_win = eval_res["win_pct"]
                sz = export_fp16_bin(raw_model, args.export_bin)
                torch.save({"model": raw_model.state_dict(), "win_pct": best_win, "env_steps": env_steps}, os.path.join(args.out_dir, "best.pt"))
                print(f"[export] New best win={best_win:.1f}% -> {args.export_bin} ({sz/1024/1024:.3f} MiB)", flush=True)

        if (now - last_save_t) >= 600.0:
            last_save_t = now
            torch.save({"model": raw_model.state_dict(), "win_pct": best_win, "env_steps": env_steps}, os.path.join(args.out_dir, "latest.pt"))

    # Final eval & save
    eval_res = evaluate_vs_heuristic(raw_model, eval_env)
    torch.save({"model": raw_model.state_dict(), "win_pct": eval_res["win_pct"], "env_steps": env_steps}, os.path.join(args.out_dir, "latest.pt"))
    if eval_res["win_pct"] >= best_win:
        best_win = eval_res["win_pct"]
        sz = export_fp16_bin(raw_model, args.export_bin)
        torch.save({"model": raw_model.state_dict(), "win_pct": best_win, "env_steps": env_steps}, os.path.join(args.out_dir, "best.pt"))
        print(f"[export] Final best win={best_win:.1f}% -> {args.export_bin} ({sz/1024/1024:.3f} MiB)", flush=True)
    print(
        f"[DONE] elapsed={time.monotonic()-t_start:.1f}s env_steps={env_steps:,} "
        f"final_win={eval_res['win_pct']:.1f}% best_win={best_win:.1f}% rank={eval_res['avg_rank']:.2f}",
        flush=True,
    )


if __name__ == "__main__":
    main()
