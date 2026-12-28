"""Pure PyTorch GPU-vectorized 32x32 8-player FFA Generals.io environment
with persistent fair Fog-of-War memory, compressed rollout snapshot encoding,
permutation-invariant enemy leaderboard features, and privileged critic state."""

from collections import deque
import multiprocessing as mp
import os
import numpy as np
import torch
import torch.nn.functional as F

H = 32
W = 32
N_CELLS = H * W
N_FACTIONS = 8
MAX_STEPS = 2000

EMPTY = 0
MOUNTAIN = 1
CITY = 2
GENERAL = 3

NOOP_ACTION = 8 * N_CELLS  # 8192
N_ACTIONS = NOOP_ACTION + 1  # 8193

OBS_CHANNELS = 32
CRITIC_CHANNELS = 12

# Persistent memory bit flags (uint8)
MEM_EXPLORED = 1
MEM_KNOWN_MTN = 2
MEM_KNOWN_CITY = 4
MEM_KNOWN_EGEN = 8
MEM_KNOWN_EOWNER_ALIVE = 16

# Direction deltas (dy, dx): 0=N, 1=E, 2=S, 3=W
DY = (-1, 0, 1, 0)
DX = (0, 1, 0, -1)


def _manhattan(a: int, b: int) -> int:
    return abs((a % W) - (b % W)) + abs((a // W) - (b // W))


def _generate_one_map(rng: np.random.Generator, close_spawn: bool = False):
    target_mountains = int(round(N_CELLS * 0.12))
    target_cities = max(12, int(N_CELLS * 0.018))
    for attempt in range(60):
        tt = np.zeros(N_CELLS, dtype=np.int8)
        ca = np.zeros(N_CELLS, dtype=np.int16)
        gens = np.full(N_FACTIONS, -1, dtype=np.int64)

        m_list = []
        tries = 0
        while len(m_list) < target_mountains and tries < target_mountains * 8:
            tries += 1
            if m_list and rng.random() < 0.68:
                base = m_list[int(rng.integers(0, len(m_list)))]
                d = int(rng.integers(0, 4))
                nx = (base % W) + DX[d]
                ny = (base // W) + DY[d]
                if 0 <= nx < W and 0 <= ny < H:
                    cand = ny * W + nx
                else:
                    continue
            else:
                cand = int(rng.integers(0, N_CELLS))
            if tt[cand] == EMPTY:
                tt[cand] = MOUNTAIN
                m_list.append(cand)

        if close_spawn:
            win = 16
            x0 = int(rng.integers(0, W - win + 1))
            y0 = int(rng.integers(0, H - win + 1))
            min_dist = 5 if attempt <= 25 else 4
        else:
            win = W
            x0 = 0
            y0 = 0
            min_dist = 11 if attempt <= 20 else 8

        gens_ok = True
        for p in range(N_FACTIONS):
            placed = False
            for _ in range(300):
                gx = x0 + int(rng.integers(0, win))
                gy = y0 + int(rng.integers(0, win))
                idx = gy * W + gx
                if tt[idx] != EMPTY:
                    continue
                if all(_manhattan(idx, int(gens[q])) >= min_dist for q in range(p)):
                    gens[p] = idx
                    tt[idx] = GENERAL
                    placed = True
                    break
            if not placed:
                gens_ok = False
                break
        if not gens_ok:
            continue

        c_placed = 0
        c_tries = 0
        while c_placed < target_cities and c_tries < target_cities * 30:
            c_tries += 1
            idx = int(rng.integers(0, N_CELLS))
            if tt[idx] != EMPTY:
                continue
            if any(_manhattan(idx, int(gens[p])) < 2 for p in range(N_FACTIONS)):
                continue
            tt[idx] = CITY
            ca[idx] = int(rng.integers(40, 51))
            c_placed += 1

        vis = np.zeros(N_CELLS, dtype=np.bool_)
        q = deque([int(gens[0])])
        vis[int(gens[0])] = True
        while q:
            cur = q.popleft()
            cx = cur % W
            cy = cur // W
            for d in range(4):
                nx = cx + DX[d]
                ny = cy + DY[d]
                if 0 <= nx < W and 0 <= ny < H:
                    nxt = ny * W + nx
                    if not vis[nxt] and tt[nxt] != MOUNTAIN:
                        vis[nxt] = True
                        q.append(nxt)

        if not all(vis[int(gens[p])] for p in range(N_FACTIONS)):
            continue
        passable = int((tt != MOUNTAIN).sum())
        if passable == 0 or vis.sum() / passable < 0.95:
            continue

        unreachable = (~vis) & (tt != MOUNTAIN)
        tt[unreachable] = MOUNTAIN
        ca[unreachable] = 0
        return tt, gens, ca

    # Guaranteed fallback
    tt = np.zeros(N_CELLS, dtype=np.int8)
    ca = np.zeros(N_CELLS, dtype=np.int16)
    if close_spawn:
        gens = np.array(
            [
                9 * W + 9, 9 * W + 15, 9 * W + 21,
                15 * W + 9, 15 * W + 21,
                21 * W + 9, 21 * W + 15, 21 * W + 21,
            ],
            dtype=np.int64,
        )
    else:
        gens = np.array(
            [
                3 * W + 3, 3 * W + 15, 3 * W + 28,
                15 * W + 3, 15 * W + 28,
                28 * W + 3, 28 * W + 15, 28 * W + 28,
            ],
            dtype=np.int64,
        )
    for g in gens:
        tt[g] = GENERAL
    return tt, gens, ca


def _gen_map_batch(args):
    seed, count, close_spawn = args
    rng = np.random.default_rng(seed)
    tts, gens_list, cas = [], [], []
    for _ in range(count):
        tt, g, ca = _generate_one_map(rng, close_spawn=close_spawn)
        tts.append(tt)
        gens_list.append(g)
        cas.append(ca)
    return np.stack(tts, axis=0), np.stack(gens_list, axis=0), np.stack(cas, axis=0)


def _build_d4_perms(device: torch.device) -> torch.Tensor:
    base = np.arange(N_CELLS, dtype=np.int64).reshape(H, W)
    perms = []
    for k in range(4):
        rot = np.rot90(base, k)
        perms.append(rot.reshape(-1).copy())
        perms.append(np.fliplr(rot).reshape(-1).copy())
    return torch.from_numpy(np.stack(perms, axis=0)).to(device)


def _orth_shift_bool(t: torch.Tensor) -> torch.Tensor:
    pad = F.pad(t.float(), (1, 1, 1, 1), value=0.0) > 0.5
    return torch.stack((pad[:, :-2, 1:-1], pad[:, 1:-1, 2:], pad[:, 2:, 1:-1], pad[:, 1:-1, :-2]), dim=1)


def _orth_shift_float(t: torch.Tensor, pad_val: float = 0.0) -> torch.Tensor:
    pad = F.pad(t, (1, 1, 1, 1), value=pad_val)
    return torch.stack((pad[:, :-2, 1:-1], pad[:, 1:-1, 2:], pad[:, 2:, 1:-1], pad[:, 1:-1, :-2]), dim=1)


def _orth_max(t: torch.Tensor) -> torch.Tensor:
    pad = F.pad(t, (1, 1, 1, 1), value=0.0)
    m = torch.maximum(pad[:, :-2, 1:-1], pad[:, 2:, 1:-1])
    m = torch.maximum(m, pad[:, 1:-1, :-2])
    m = torch.maximum(m, pad[:, 1:-1, 2:])
    return m


class GeneralsGPUEnv:
    def __init__(
        self,
        num_envs: int,
        device: torch.device,
        bank_size: int = 4096,
        seed: int = 42,
        curriculum: str = "standard",
    ):
        self.B = num_envs
        self.device = device
        self.curriculum = curriculum
        self.close_spawn = (curriculum == "close")
        self.ar = torch.arange(num_envs, device=device)
        self.f_ids = torch.arange(N_FACTIONS, dtype=torch.int64, device=device)

        # Precompute coordinate planes in [-1, 1]
        ys = torch.linspace(-1.0, 1.0, H, device=device).view(H, 1).expand(H, W)
        xs = torch.linspace(-1.0, 1.0, W, device=device).view(1, W).expand(H, W)
        self.coord_y = ys.contiguous()
        self.coord_x = xs.contiguous()

        if bank_size >= 256:
            n_workers = min(16, os.cpu_count() or 4)
            base_cnt = bank_size // n_workers
            rem = bank_size % n_workers
            tasks = []
            for wi in range(n_workers):
                cnt = base_cnt + (1 if wi < rem else 0)
                if cnt > 0:
                    tasks.append((seed + wi * 10007, cnt, self.close_spawn))
            with mp.get_context("spawn").Pool(len(tasks)) as pool:
                parts = pool.map(_gen_map_batch, tasks)
            all_tt = np.concatenate([p[0] for p in parts], axis=0)
            all_gens = np.concatenate([p[1] for p in parts], axis=0)
            all_ca = np.concatenate([p[2] for p in parts], axis=0)
        else:
            all_tt, all_gens, all_ca = _gen_map_batch((seed, bank_size, self.close_spawn))
        self.bank_size = bank_size
        self.bank_tt = torch.from_numpy(all_tt).to(device=device, dtype=torch.int8)
        self.bank_gens = torch.from_numpy(all_gens).to(device=device, dtype=torch.int64)
        self.bank_ca = torch.from_numpy(all_ca).to(device=device, dtype=torch.int16)

        self.d4_perms = _build_d4_perms(device)  # (8, 1024)
        inv = np.zeros((8, N_CELLS), dtype=np.int64)
        d4_np = self.d4_perms.cpu().numpy()
        for k in range(8):
            inv[k, d4_np[k]] = np.arange(N_CELLS, dtype=np.int64)
        self.d4_inv = torch.from_numpy(inv).to(device)

        dst_lut = np.full((N_CELLS, 4), -1, dtype=np.int64)
        for i in range(N_CELLS):
            x = i % W
            y = i // W
            for d in range(4):
                nx = x + DX[d]
                ny = y + DY[d]
                if 0 <= nx < W and 0 <= ny < H:
                    dst_lut[i, d] = ny * W + nx
        self.dst_lut = torch.from_numpy(dst_lut).to(device)

        # Live environment state in VRAM
        self.tile_type = torch.zeros((self.B, N_CELLS), dtype=torch.int8, device=device)
        self.owner = torch.full((self.B, N_CELLS), -1, dtype=torch.int8, device=device)
        self.army = torch.zeros((self.B, N_CELLS), dtype=torch.int32, device=device)
        self.prev_army_1 = torch.zeros((self.B, N_CELLS), dtype=torch.int16, device=device)
        self.prev_army_2 = torch.zeros((self.B, N_CELLS), dtype=torch.int16, device=device)
        self.prev_army_3 = torch.zeros((self.B, N_CELLS), dtype=torch.int16, device=device)

        self.alive = torch.ones((self.B, N_FACTIONS), dtype=torch.bool, device=device)
        self.gen_idx = torch.zeros((self.B, N_FACTIONS), dtype=torch.int64, device=device)
        self.half_turn = torch.zeros((self.B,), dtype=torch.int32, device=device)
        self.last_from = torch.full((self.B, N_FACTIONS), -1, dtype=torch.int16, device=device)
        self.last_to = torch.full((self.B, N_FACTIONS), -1, dtype=torch.int16, device=device)
        self.elim_rank = torch.zeros((self.B, N_FACTIONS), dtype=torch.int32, device=device)
        self.f_army = torch.ones((self.B, N_FACTIONS), dtype=torch.int32, device=device)
        self.prev_f_army = torch.ones((self.B, N_FACTIONS), dtype=torch.int32, device=device)
        self.drop_timer = torch.zeros((self.B, N_FACTIONS), dtype=torch.int16, device=device)
        self.f_land = torch.ones((self.B, N_FACTIONS), dtype=torch.int32, device=device)
        self.f_cities = torch.ones((self.B, N_FACTIONS), dtype=torch.int32, device=device)

        # Persistent fair Fog-of-War memory per (B, 8, 1024)
        self.mem_flags = torch.zeros((self.B, N_FACTIONS, N_CELLS), dtype=torch.uint8, device=device)
        self.mem_eowner = torch.full((self.B, N_FACTIONS, N_CELLS), -1, dtype=torch.int8, device=device)
        self.mem_earmy = torch.zeros((self.B, N_FACTIONS, N_CELLS), dtype=torch.uint8, device=device)
        self.mem_age = torch.full((self.B, N_FACTIONS, N_CELLS), 255, dtype=torch.uint8, device=device)

        self.reset_all()

    def reset_all(self, deterministic_offset: int = -1, seat_rotate: int = 0) -> None:
        mask = torch.ones((self.B,), dtype=torch.bool, device=self.device)
        self.reset_masked(mask, deterministic_offset=deterministic_offset, seat_rotate=seat_rotate)

    def reset_masked(self, mask: torch.Tensor, deterministic_offset: int = -1, seat_rotate: int = 0) -> None:
        idxs = mask.nonzero(as_tuple=False).squeeze(-1)
        m = int(idxs.numel())
        if m == 0:
            return
        if deterministic_offset >= 0:
            map_ids = (torch.arange(m, device=self.device) + deterministic_offset) % self.bank_size
            d4_ids = torch.zeros((m,), dtype=torch.int64, device=self.device)
            base_f = (torch.arange(N_FACTIONS, dtype=torch.int64, device=self.device) + seat_rotate) % N_FACTIONS
            fperm = base_f.unsqueeze(0).expand(m, N_FACTIONS)
        else:
            map_ids = torch.randint(0, self.bank_size, (m,), device=self.device)
            d4_ids = torch.randint(0, 8, (m,), device=self.device)
            fperm = torch.argsort(torch.rand((m, N_FACTIONS), device=self.device), dim=1)

        perm = self.d4_perms[d4_ids]
        inv_perm = self.d4_inv[d4_ids]
        tt = self.bank_tt[map_ids].gather(1, perm)
        ca = self.bank_ca[map_ids].gather(1, perm).to(torch.int32)
        orig_gens = self.bank_gens[map_ids]
        rot_gens = inv_perm.gather(1, orig_gens)
        new_gens = rot_gens.gather(1, fperm)

        ow = torch.full((m, N_CELLS), -1, dtype=torch.int8, device=self.device)
        ar = ca.clone()
        mar = torch.arange(m, device=self.device)
        for p in range(N_FACTIONS):
            gp = new_gens[:, p]
            ow[mar, gp] = p
            ar[mar, gp] = 1

        ar16 = ar.clamp(0, 32000).to(torch.int16)
        self.tile_type[idxs] = tt
        self.owner[idxs] = ow
        self.army[idxs] = ar
        self.prev_army_1[idxs] = ar16
        self.prev_army_2[idxs] = ar16
        self.prev_army_3[idxs] = ar16
        self.alive[idxs] = True
        self.gen_idx[idxs] = new_gens
        self.half_turn[idxs] = 0
        self.last_from[idxs] = -1
        self.last_to[idxs] = -1
        self.elim_rank[idxs] = 0
        self.f_army[idxs] = 1
        self.prev_f_army[idxs] = 1
        self.drop_timer[idxs] = 0
        self.f_land[idxs] = 1
        self.f_cities[idxs] = 1

        self.mem_flags[idxs] = 0
        self.mem_eowner[idxs] = -1
        self.mem_earmy[idxs] = 0
        self.mem_age[idxs] = 255
        self._update_memory_subset(idxs, increment_age=False)

    @torch.no_grad()
    def _update_memory_subset(self, idxs: torch.Tensor, increment_age: bool = True) -> None:
        m = int(idxs.numel())
        if m == 0:
            return
        ow = self.owner[idxs]            # (m, 1024)
        tt = self.tile_type[idxs]        # (m, 1024)
        ar = self.army[idxs].float()     # (m, 1024)
        al = self.alive[idxs]            # (m, 8)

        mf = self.mem_flags[idxs]        # (m, 8, 1024)
        mo = self.mem_eowner[idxs]       # (m, 8, 1024)
        ma = self.mem_earmy[idxs]        # (m, 8, 1024)
        mg = self.mem_age[idxs]          # (m, 8, 1024)

        if increment_age:
            mg = torch.clamp(mg.to(torch.int16) + 1, 0, 255).to(torch.uint8)

        # Quantize log_army: clamp(log1p(ar)/6, 0, 1.5) -> uint8 [0..255]
        log_ar_q = (torch.log1p(ar.clamp(min=0.0)) * (1.0 / 6.0) / 1.5).clamp(0.0, 1.0)
        ar_u8 = (log_ar_q * 255.0 + 0.5).to(torch.uint8)  # (m, 1024)

        is_mtn_t = tt == MOUNTAIN
        is_city_t = tt == CITY
        is_gen_t = tt == GENERAL
        is_neutral_t = ow < 0

        f_i8 = self.f_ids.to(torch.int8).view(1, N_FACTIONS, 1)
        ow_e = ow.unsqueeze(1)                       # (m, 1, 1024)
        own = (ow_e == f_i8) & al.unsqueeze(2)       # (m, 8, 1024)
        vis = (
            F.max_pool2d(own.view(m * N_FACTIONS, 1, H, W).float(), kernel_size=3, stride=1, padding=1)
            .view(m, N_FACTIONS, N_CELLS)
            > 0.5
        )
        vis_enemy = vis & (ow_e >= 0) & (ow_e != f_i8)
        vis_ncity = vis & is_neutral_t.unsqueeze(1) & is_city_t.unsqueeze(1)

        # Update flags on visible tiles
        new_bits = torch.full_like(mf, MEM_EXPLORED)
        new_bits = new_bits | (is_mtn_t.unsqueeze(1).to(torch.uint8) * MEM_KNOWN_MTN)
        new_bits = new_bits | (is_city_t.unsqueeze(1).to(torch.uint8) * MEM_KNOWN_CITY)
        new_bits = new_bits | ((vis_enemy & is_gen_t.unsqueeze(1)).to(torch.uint8) * MEM_KNOWN_EGEN)
        new_bits = new_bits | (vis_enemy.to(torch.uint8) * MEM_KNOWN_EOWNER_ALIVE)

        mf = torch.where(vis, new_bits, mf)
        mo = torch.where(vis, torch.where(vis_enemy, ow_e.expand_as(mo), torch.full_like(mo, -1)), mo)
        ma = torch.where(vis, torch.where(vis_enemy | vis_ncity, ar_u8.unsqueeze(1).expand_as(ma), torch.zeros_like(ma)), ma)
        mg = torch.where(vis, torch.zeros_like(mg), mg)

        self.mem_flags[idxs] = mf
        self.mem_eowner[idxs] = mo
        self.mem_earmy[idxs] = ma
        self.mem_age[idxs] = mg

    def _recompute_stats(self) -> None:
        ow = self.owner
        ar = self.army
        is_c = (self.tile_type == CITY) | (self.tile_type == GENERAL)
        for p in range(N_FACTIONS):
            m = ow == p
            self.f_land[:, p] = m.sum(dim=1, dtype=torch.int32)
            self.f_army[:, p] = (ar * m).sum(dim=1, dtype=torch.int32)
            self.f_cities[:, p] = (m & is_c).sum(dim=1, dtype=torch.int32)

    def potential(self, army_w: float = 0.5, land_w: float = 0.3, city_w: float = 0.2) -> torch.Tensor:
        """Strictly bounded PBRS potential in [-1, 1] relative to strongest living opponent.
        Equals 0 when player is dead OR when match has terminated (sole survivor)."""
        alive_f = self.alive.float()
        alive_cnt = alive_f.sum(dim=1, keepdim=True)
        non_term = (alive_cnt >= 2.0).float()

        fa = self.f_army.clamp(min=0).float() * alive_f
        fl = self.f_land.clamp(min=0).float() * alive_f
        fc = self.f_cities.clamp(min=0).float() * alive_f

        # Max over living opponents q != p (masked by -1 on self)
        eye = torch.eye(N_FACTIONS, device=self.device, dtype=torch.bool).unsqueeze(0)
        fa_e = fa.unsqueeze(1).expand(self.B, N_FACTIONS, N_FACTIONS).masked_fill(eye, -1.0)
        fl_e = fl.unsqueeze(1).expand(self.B, N_FACTIONS, N_FACTIONS).masked_fill(eye, -1.0)
        fc_e = fc.unsqueeze(1).expand(self.B, N_FACTIONS, N_FACTIONS).masked_fill(eye, -1.0)

        opp_a = fa_e.amax(dim=2).clamp(min=0.0)
        opp_l = fl_e.amax(dim=2).clamp(min=0.0)
        opp_c = fc_e.amax(dim=2).clamp(min=0.0)

        phi_a = torch.tanh((torch.log1p(fa) - torch.log1p(opp_a)) * 0.5)
        phi_l = torch.tanh((torch.log1p(fl) - torch.log1p(opp_l)) * 0.5)
        phi_c = torch.tanh((torch.log1p(fc) - torch.log1p(opp_c)) * 0.5)
        return (army_w * phi_a + land_w * phi_l + city_w * phi_c) * alive_f * non_term

    @torch.no_grad()
    def capture_snapshot(self):
        return {
            "tt": self.tile_type.clone(),
            "ow": self.owner.clone(),
            "ar": self.army.clamp(0, 32000).to(torch.int16),
            "p1": self.prev_army_1.clone(),
            "p3": self.prev_army_3.clone(),
            "alive": self.alive.clone(),
            "f_army": self.f_army.clone(),
            "f_land": self.f_land.clone(),
            "ht": self.half_turn.clamp(0, 32000).to(torch.int16),
            "lf": self.last_from.clone(),
            "lt": self.last_to.clone(),
            "mem_flags": self.mem_flags.clone(),
            "mem_eowner": self.mem_eowner.clone(),
            "mem_earmy": self.mem_earmy.clone(),
            "mem_age": self.mem_age.clone(),
        }

    @torch.no_grad()
    def step(self, actions_all: torch.Tensor):
        """Step all B envs with actions_all (B, 8) int64. Distinguishes terminated vs truncated."""
        B = self.B
        ar = self.ar

        # Shift short-term army history
        self.prev_army_3.copy_(self.prev_army_2)
        self.prev_army_2.copy_(self.prev_army_1)
        self.prev_army_1.copy_(self.army.clamp(0, 32000).to(torch.int16))

        self.half_turn += 1

        city_tick = (self.half_turn % 2) == 0
        land_tick = (self.half_turn % 50) == 0
        owned_any = self.owner >= 0
        is_prod = (self.tile_type == CITY) | (self.tile_type == GENERAL)
        self.army += (owned_any & land_tick[:, None]).to(torch.int32)
        self.army += (owned_any & city_tick[:, None] & is_prod).to(torch.int32)

        order = torch.argsort(torch.rand((B, N_FACTIONS), device=self.device), dim=1)

        kills = torch.zeros((B, N_FACTIONS), dtype=torch.float32, device=self.device)
        city_caps = torch.zeros((B, N_FACTIONS), dtype=torch.float32, device=self.device)
        died = torch.zeros((B, N_FACTIONS), dtype=torch.bool, device=self.device)

        for slot in range(N_FACTIONS):
            p = order[:, slot]
            act = actions_all[ar, p]
            is_noop = act >= NOOP_ACTION
            act_clamped = act.clamp(0, NOOP_ACTION - 1)
            ch = act_clamped // N_CELLS
            src = act_clamped % N_CELLS
            d_idx = ch >> 1
            is_half = (ch & 1) == 1

            dst_raw = self.dst_lut[src, d_idx]
            in_bounds = dst_raw >= 0
            dst = dst_raw.clamp(min=0)

            p_alive = self.alive[ar, p]
            src_ow = self.owner[ar, src]
            src_ar = self.army[ar, src]
            dst_ow = self.owner[ar, dst]
            dst_ar = self.army[ar, dst]
            dst_tt = self.tile_type[ar, dst]

            valid = (
                p_alive
                & (~is_noop)
                & in_bounds
                & (src_ow.to(torch.int64) == p)
                & (src_ar > 1)
                & (dst_tt != MOUNTAIN)
            )
            send = torch.where(is_half, src_ar >> 1, src_ar - 1)
            valid = valid & (send > 0)
            send = torch.where(valid, send, torch.zeros_like(send))

            self.army[ar, src] = src_ar - send

            is_friendly = dst_ow.to(torch.int64) == p
            capture = valid & (~is_friendly) & (send > dst_ar)
            hold_loss = valid & (~is_friendly) & (send <= dst_ar)
            merge = valid & is_friendly

            new_dst_ar = dst_ar.clone()
            new_dst_ar = torch.where(merge, dst_ar + send, new_dst_ar)
            new_dst_ar = torch.where(capture, send - dst_ar, new_dst_ar)
            new_dst_ar = torch.where(hold_loss, dst_ar - send, new_dst_ar)
            self.army[ar, dst] = new_dst_ar
            self.owner[ar, dst] = torch.where(capture, p.to(torch.int8), dst_ow)

            src_i16 = src.to(torch.int16)
            dst_i16 = dst.to(torch.int16)
            self.last_from[ar, p] = torch.where(valid, src_i16, self.last_from[ar, p])
            self.last_to[ar, p] = torch.where(valid, dst_i16, self.last_to[ar, p])

            cap_city = capture & (dst_tt == CITY)
            city_caps.scatter_add_(1, p.unsqueeze(1), cap_city.unsqueeze(1).float())

            kill_mask = capture & (dst_tt == GENERAL) & (dst_ow >= 0) & (dst_ow.to(torch.int64) != p)
            if kill_mask.any():
                dst_ow_i64 = dst_ow.to(torch.int64)
                vic_safe = dst_ow_i64.clamp(min=0)
                vic_match = torch.where(kill_mask, dst_ow_i64, torch.full_like(p, -2))
                alive_before = self.alive.sum(dim=1, dtype=torch.int32)

                self.elim_rank[ar, vic_safe] = torch.where(kill_mask, alive_before, self.elim_rank[ar, vic_safe])
                self.alive[ar, vic_safe] = torch.where(kill_mask, torch.zeros_like(kill_mask), self.alive[ar, vic_safe])
                died[ar, vic_safe] = died[ar, vic_safe] | kill_mask
                kills.scatter_add_(1, p.unsqueeze(1), kill_mask.unsqueeze(1).float())
                self.tile_type[ar, dst] = torch.where(kill_mask, torch.full_like(dst_tt, CITY), dst_tt)
                self.gen_idx[ar, vic_safe] = torch.where(kill_mask, torch.full_like(vic_safe, -1), self.gen_idx[ar, vic_safe])

                vic_tiles = self.owner == vic_match[:, None].to(torch.int8)
                self.owner = torch.where(vic_tiles, p[:, None].to(torch.int8), self.owner)
                halved = ((self.army + 1) >> 1).clamp(min=1)
                self.army = torch.where(vic_tiles, halved, self.army)

                # Update EVERY faction's memory for killed victim tiles & captured general -> city
                k_envs = kill_mask.nonzero(as_tuple=False).squeeze(-1)
                k_vic = vic_safe[k_envs].to(torch.int8)
                k_kil = p[k_envs].to(torch.int8)
                k_dst = dst[k_envs]
                mo_k = self.mem_eowner[k_envs]
                mf_k = self.mem_flags[k_envs]
                is_v_mem = mo_k == k_vic.view(-1, 1, 1)
                clear_bits = ~(MEM_KNOWN_EGEN | MEM_KNOWN_EOWNER_ALIVE) & 0xFF
                mf_k = torch.where(is_v_mem, mf_k & clear_bits, mf_k)
                new_mo_val = torch.where(
                    self.f_ids.to(torch.int8).view(1, N_FACTIONS, 1) == k_kil.view(-1, 1, 1),
                    torch.full((k_envs.numel(), N_FACTIONS, 1), -1, dtype=torch.int8, device=self.device),
                    k_kil.view(-1, 1, 1).expand(-1, N_FACTIONS, 1),
                ).expand_as(mo_k)
                mo_k = torch.where(is_v_mem, new_mo_val, mo_k)
                # Captured general tile becomes known city if previously explored
                kar = torch.arange(k_envs.numel(), device=self.device)
                tile_f = mf_k[kar, :, k_dst]
                was_exp = (tile_f & MEM_EXPLORED) != 0
                tile_f = torch.where(was_exp, (tile_f & (~MEM_KNOWN_EGEN & 0xFF)) | MEM_KNOWN_CITY, tile_f)
                mf_k[kar, :, k_dst] = tile_f
                self.mem_flags[k_envs] = mf_k
                self.mem_eowner[k_envs] = mo_k

        self.prev_f_army.copy_(self.f_army)
        self._recompute_stats()
        dropped = ((self.prev_f_army - self.f_army) >= 30) & self.alive
        self.drop_timer = torch.where(
            dropped,
            torch.full_like(self.drop_timer, 24),
            (self.drop_timer - 1).clamp(min=0),
        )
        self._update_memory_subset(self.ar, increment_age=True)

        alive_cnt = self.alive.sum(dim=1)
        terminated = alive_cnt <= 1
        truncated = (~terminated) & (self.half_turn >= MAX_STEPS)
        done = terminated | truncated

        # Strict victory: sole survivor on termination (timeout truncation is NOT a win)
        won = terminated[:, None] & self.alive
        ranks = self.elim_rank.clone()
        if done.any():
            d_envs = ar[done]
            score = (
                self.alive[d_envs].to(torch.int64) * 10_000_000_000
                + self.f_army[d_envs].to(torch.int64) * 1000
                + self.f_land[d_envs].to(torch.int64)
            )
            still_alive = self.alive[d_envs]
            order_desc = score.argsort(dim=1, descending=True)
            rank_vals = torch.arange(1, N_FACTIONS + 1, device=self.device, dtype=torch.int32).unsqueeze(0).expand_as(order_desc)
            assigned = torch.zeros_like(ranks[d_envs])
            assigned.scatter_(1, order_desc, rank_vals)
            ranks[d_envs] = torch.where(still_alive, assigned, ranks[d_envs])

        return {
            "kills": kills,
            "city_caps": city_caps,
            "died": died,
            "won": won,
            "terminated": terminated,
            "truncated": truncated,
            "done": done,
            "ranks": ranks,
            "elim_rank": self.elim_rank.clone(),
            "half_turn": self.half_turn.clone(),
            "phi": self.potential(),
        }

    @torch.no_grad()
    def encode_from_batch(
        self,
        tt: torch.Tensor,
        ow: torch.Tensor,
        ar: torch.Tensor,
        p1: torch.Tensor,
        p3: torch.Tensor,
        alive: torch.Tensor,
        f_army: torch.Tensor,
        f_land: torch.Tensor,
        ht: torch.Tensor,
        lf: torch.Tensor,
        lt: torch.Tensor,
        mem_flags: torch.Tensor,
        mem_eowner: torch.Tensor,
        mem_earmy: torch.Tensor,
        mem_age: torch.Tensor,
        faction_ids: torch.Tensor,
        out_dtype: torch.dtype = torch.bfloat16,
        need_priv: bool = False,
        need_mask: bool = True,
    ):
        """Encode arbitrary batch M of compact snapshots into (obs: M×32×32×32, priv: M×12×32×32|None, mask: M×8193|None)."""
        M = tt.shape[0]
        mar = torch.arange(M, device=self.device)
        fid = faction_ids.to(torch.int64)
        fid_i8 = fid.to(torch.int8).view(M, 1, 1)

        tt_g = tt.view(M, H, W)
        ow_g = ow.view(M, H, W)
        ar_f = ar.view(M, H, W).float()
        p1_f = p1.view(M, H, W).float()
        p3_f = p3.view(M, H, W).float()

        p_alive = alive[mar, fid].view(M, 1, 1)
        own = (ow_g == fid_i8) & p_alive
        vis = F.max_pool2d(own.float().unsqueeze(1), kernel_size=3, stride=1, padding=1).squeeze(1) > 0.5
        unseen = ~vis

        is_mtn = tt_g == MOUNTAIN
        is_city = tt_g == CITY
        is_gen = tt_g == GENERAL
        is_neutral = ow_g < 0
        is_enemy = (ow_g >= 0) & (ow_g != fid_i8)

        vis_enemy = vis & is_enemy
        vis_ncity = vis & is_neutral & is_city
        obs_mtn = is_mtn | (unseen & is_neutral & is_city)

        log_ar = torch.log1p(ar_f.clamp(min=0.0)) * (1.0 / 6.0)
        d1 = (torch.log1p(ar_f.clamp(min=0.0)) - torch.log1p(p1_f.clamp(min=0.0))) * 0.5
        d3 = (torch.log1p(ar_f.clamp(min=0.0)) - torch.log1p(p3_f.clamp(min=0.0))) * 0.5
        d1 = d1.clamp(-1.0, 1.0)
        d3 = d3.clamp(-1.0, 1.0)

        # Persistent memory channels
        mf_g = mem_flags.view(M, H, W)
        mo_g = mem_eowner.view(M, H, W)
        ma_g = mem_earmy.view(M, H, W).float() * (1.5 / 255.0)
        mg_g = mem_age.view(M, H, W).float()

        mem_exp = ((mf_g & MEM_EXPLORED) != 0).float()
        mem_km = ((mf_g & MEM_KNOWN_MTN) != 0).float()
        mem_kc = ((mf_g & MEM_KNOWN_CITY) != 0).float()
        mem_kg = ((mf_g & MEM_KNOWN_EGEN) != 0).float()
        mem_ka = ((mf_g & MEM_KNOWN_EOWNER_ALIVE) != 0)
        mem_fresh = torch.exp(-mg_g * (1.0 / 30.0))
        mem_rem_enemy = unseen & (mo_g >= 0) & mem_ka

        # Permutation-invariant public leaderboard features
        alive_f = alive.float()
        self_mask = F.one_hot(fid, N_FACTIONS).bool()
        opp_alive = alive & (~self_mask)
        fa_f = f_army.clamp(min=0).float()
        fl_f = f_land.clamp(min=0).float()
        my_army = fa_f[mar, fid].view(M, 1, 1)
        my_land = fl_f[mar, fid].view(M, 1, 1)
        max_opp_army = fa_f.masked_fill(~opp_alive, -1.0).amax(dim=1).clamp(min=0.0)
        max_opp_land = fl_f.masked_fill(~opp_alive, -1.0).amax(dim=1).clamp(min=0.0)

        # Map enemy owner on visible OR remembered-enemy tiles to public stats
        e_owner_idx = torch.where(vis_enemy, ow_g, mo_g).clamp(min=0, max=N_FACTIONS - 1).to(torch.int64).view(M, N_CELLS)
        e_tile_mask = (vis_enemy | mem_rem_enemy).float()
        eo_army = fa_f.gather(1, e_owner_idx).view(M, H, W)
        eo_land = fl_f.gather(1, e_owner_idx).view(M, H, W)
        eo_rel_army = ((torch.log1p(eo_army) - torch.log1p(my_army)) * 0.5).clamp(-2.0, 2.0) * 0.5 * e_tile_mask
        eo_rel_land = ((torch.log1p(eo_land) - torch.log1p(my_land)) * 0.5).clamp(-2.0, 2.0) * 0.5 * e_tile_mask
        eo_is_leader = (eo_army >= (max_opp_army.view(M, 1, 1) - 0.5)).float() * e_tile_mask * (max_opp_army.view(M, 1, 1) > 0.0).float()

        # Short-term last_from / last_to
        lf_mask = torch.zeros((M, N_CELLS), dtype=torch.float32, device=self.device)
        lt_mask = torch.zeros((M, N_CELLS), dtype=torch.float32, device=self.device)
        lf_i = lf.to(torch.int64)
        lt_i = lt.to(torch.int64)
        lf_mask.scatter_(1, lf_i.clamp(min=0).unsqueeze(1), (lf_i >= 0).unsqueeze(1).float())
        lt_mask.scatter_(1, lt_i.clamp(min=0).unsqueeze(1), (lt_i >= 0).unsqueeze(1).float())

        ht_f = ht.float()
        turn_prog_50 = ((ht_f % 50.0) * (1.0 / 50.0)).view(M, 1, 1).expand(M, H, W)
        turn_city = (ht_f % 2.0).view(M, 1, 1).expand(M, H, W)
        opp_alive_frac = (opp_alive.float().sum(dim=1) * (1.0 / 7.0)).view(M, 1, 1).expand(M, H, W)
        my_rel_leader = ((torch.log1p(my_army) - torch.log1p(max_opp_army.view(M, 1, 1))) * 0.5).clamp(-2.0, 2.0) * 0.5
        my_rel_leader = my_rel_leader.expand(M, H, W)
        cy = self.coord_y.unsqueeze(0).expand(M, H, W)
        cx = self.coord_x.unsqueeze(0).expand(M, H, W)

        vis_f = vis.float()
        own_f = own.float()
        obs = torch.stack((
            own_f,
            log_ar * own_f,
            vis_enemy.float(),
            log_ar * vis_enemy.float(),
            vis_ncity.float(),
            log_ar * vis_ncity.float(),
            obs_mtn.float(),
            unseen.float(),
            (own & is_gen).float(),
            (vis_enemy & is_gen).float(),
            (own & is_city).float(),
            (vis_enemy & is_city).float(),
            # 12..18 persistent memory
            mem_exp,
            mem_km,
            mem_kc,
            mem_kg,
            unseen.float() * ma_g,
            mem_fresh,
            mem_rem_enemy.float(),
            # 19..21 permutation-invariant public enemy stats
            eo_rel_army,
            eo_rel_land,
            eo_is_leader,
            # 22..25 short-term action & army changes
            lf_mask.view(M, H, W),
            lt_mask.view(M, H, W),
            vis_f * d1,
            vis_f * d3,
            # 26..31 global cycles & coords
            turn_prog_50,
            turn_city,
            opp_alive_frac,
            my_rel_leader,
            cy,
            cx,
        ), dim=1).to(out_dtype)

        priv_obs = None
        if need_priv:
            is_c_or_g = is_city | is_gen
            my_cities = (own & is_c_or_g).float().sum(dim=(1, 2), keepdim=True)
            my_city_plane = (my_cities * (1.0 / 8.0)).clamp(0.0, 2.0).expand(M, H, W)
            full_eo_idx = ow_g.clamp(min=0, max=N_FACTIONS - 1).to(torch.int64).view(M, N_CELLS)
            full_eo_army = fa_f.gather(1, full_eo_idx).view(M, H, W)
            full_leader = is_enemy.float() * (full_eo_army >= (max_opp_army.view(M, 1, 1) - 0.5)).float() * (max_opp_army.view(M, 1, 1) > 0.0).float()
            rel_land_lead = ((torch.log1p(my_land) - torch.log1p(max_opp_land.view(M, 1, 1))) * 0.5).clamp(-2.0, 2.0) * 0.5
            rel_land_lead = rel_land_lead.expand(M, H, W)
            priv_obs = torch.stack((
                own_f,
                log_ar * own_f,
                is_enemy.float(),
                log_ar * is_enemy.float(),
                (is_neutral & is_city).float(),
                is_mtn.float(),
                (own & is_gen).float(),
                (is_enemy & is_gen).float(),
                (is_enemy & is_city).float(),
                full_leader,
                rel_land_lead,
                my_city_plane,
            ), dim=1).to(out_dtype)

        valid_mask = None
        if need_mask:
            passable = ~is_mtn
            dst_pass = _orth_shift_bool(passable)
            src_ok = own & (ar_f > 1.5)
            valid_dir = src_ok.unsqueeze(1) & dst_pass
            valid_8 = torch.stack((
                valid_dir[:, 0], valid_dir[:, 0],
                valid_dir[:, 1], valid_dir[:, 1],
                valid_dir[:, 2], valid_dir[:, 2],
                valid_dir[:, 3], valid_dir[:, 3],
            ), dim=1).view(M, NOOP_ACTION)
            noop_col = torch.ones((M, 1), dtype=torch.bool, device=self.device)
            valid_mask = torch.cat((valid_8, noop_col), dim=1)

        return obs, priv_obs, valid_mask

    @torch.no_grad()
    def encode_obs(self, faction_id: int, out_dtype: torch.dtype = torch.bfloat16, need_priv: bool = False):
        f_vec = torch.full((self.B,), faction_id, dtype=torch.int64, device=self.device)
        return self.encode_from_batch(
            self.tile_type,
            self.owner,
            self.army,
            self.prev_army_1,
            self.prev_army_3,
            self.alive,
            self.f_army,
            self.f_land,
            self.half_turn,
            self.last_from[:, faction_id],
            self.last_to[:, faction_id],
            self.mem_flags[:, faction_id],
            self.mem_eowner[:, faction_id],
            self.mem_earmy[:, faction_id],
            self.mem_age[:, faction_id],
            f_vec,
            out_dtype=out_dtype,
            need_priv=need_priv,
            need_mask=True,
        )


@torch.no_grad()
def heuristic_policy_gpu(
    env: GeneralsGPUEnv,
    faction_id: int,
    noise_scale: float = 1.5,
    style: int = 0,
) -> torch.Tensor:
    """Multi-style GPU-vectorized fair-FoW + memory-aware heuristic bot.
    style: 0=balanced, 1=aggressive_snipe, 2=econ_city, 3=defensive_counter."""
    B = env.B
    dev = env.device
    ow = env.owner.view(B, H, W)
    ar = env.army.view(B, H, W).float()
    tt = env.tile_type.view(B, H, W)
    p_alive = env.alive[:, faction_id].view(B, 1, 1)

    own = (ow == faction_id) & p_alive
    vis = F.max_pool2d(own.float().unsqueeze(1), kernel_size=3, stride=1, padding=1).squeeze(1) > 0.5
    passable = tt != MOUNTAIN
    is_city = tt == CITY
    is_gen = tt == GENERAL
    is_neutral = ow < 0
    is_enemy = (ow >= 0) & (ow != faction_id)
    vis_enemy = vis & is_enemy
    vis_ncity = vis & is_neutral & is_city
    vis_empty = vis & is_neutral & (tt == EMPTY)

    # Use persistent memory for remembered enemy general & unexplored frontier!
    mf = env.mem_flags[:, faction_id].view(B, H, W)
    mem_exp = (mf & MEM_EXPLORED) != 0
    mem_kg = (mf & MEM_KNOWN_EGEN) != 0
    mem_kc = (mf & MEM_KNOWN_CITY) != 0

    def_w = 1.35 if style == 3 else (0.85 if style == 1 else 1.0)
    snipe_w = 1.35 if style == 1 else (0.90 if style == 2 else 1.0)
    city_w = 1.35 if style == 2 else (0.75 if style == 1 else 1.0)
    exp_w = 1.15 if style in (0, 1) else 0.95

    own_gen = own & is_gen
    gen_ar = (ar * own_gen.float()).sum(dim=(1, 2), keepdim=True)
    gen_reach = own_gen.float()
    for _ in range(3):
        gen_reach = torch.maximum(gen_reach, _orth_max(gen_reach))
    threat = vis_enemy & (gen_reach > 0.5) & (ar >= torch.clamp(gen_ar * 0.4, min=2.0))
    threat_exists = threat.any(dim=(1, 2), keepdim=True)
    def_field = torch.where(threat, torch.full_like(ar, 120.0 * def_w), torch.zeros_like(ar))
    def_field = torch.where(own_gen & threat_exists, torch.maximum(def_field, torch.full_like(ar, 100.0 * def_w)), def_field)
    pf_mask = passable.float()
    for _ in range(6):
        def_field = torch.maximum(def_field, _orth_max(def_field) * 0.86) * pf_mask

    # Snipe field: BOTH currently visible AND remembered enemy generals!
    vis_egen = vis_enemy & is_gen
    snipe_target = vis_egen | (mem_kg & (~vis))
    snipe_field = torch.where(vis_egen, torch.full_like(ar, 220.0 * snipe_w), torch.where(snipe_target, torch.full_like(ar, 150.0 * snipe_w), torch.zeros_like(ar)))
    for _ in range(14):
        snipe_field = torch.maximum(snipe_field, _orth_max(snipe_field) * 0.86) * pf_mask

    # Frontier field: prefer pushing toward unexplored land & known cities
    non_own_pass = passable & (~own)
    adj_non_own = _orth_shift_bool(non_own_pass).any(dim=1)
    frontier = own & adj_non_own
    front_field = frontier.float() * 60.0 + ((~mem_exp) & passable).float() * 14.0 + (mem_kc & (~own)).float() * (18.0 * city_w)
    own_f = own.float()
    for _ in range(20):
        front_field = torch.maximum(front_field, _orth_max(front_field) * 0.86) * (own_f + ((~own) & passable).float() * 0.15)

    dst_pass = _orth_shift_bool(passable)
    dst_own = _orth_shift_bool(own)
    dst_enemy = _orth_shift_bool(vis_enemy)
    dst_egen = _orth_shift_bool(vis_egen)
    dst_ncity = _orth_shift_bool(vis_ncity)
    dst_empty = _orth_shift_bool(vis_empty)
    dst_ecity = _orth_shift_bool(vis_enemy & is_city)
    dst_ar = _orth_shift_float(ar, pad_val=1e6)
    dst_def = _orth_shift_float(def_field, pad_val=0.0)
    dst_snipe = _orth_shift_float(snipe_field, pad_val=0.0)
    dst_front = _orth_shift_float(front_field, pad_val=0.0)

    src_send = (ar - 1.0).unsqueeze(1)
    src_valid = (own & (ar > 1.5)).unsqueeze(1) & dst_pass
    can_beat = src_send > dst_ar
    turn_ge20 = (env.half_turn >= 20).view(B, 1, 1, 1)

    lf_idx = env.last_from[:, faction_id].to(torch.int64)
    lf_map = torch.zeros((B, N_CELLS), dtype=torch.float32, device=dev)
    lf_map.scatter_(1, lf_idx.clamp(min=0).unsqueeze(1), (lf_idx >= 0).unsqueeze(1).float())
    dst_is_lf = _orth_shift_bool((lf_map > 0.5).view(B, H, W))

    scores = torch.full((B, 4, H, W), -1e9, dtype=torch.float32, device=dev)

    gather_gain = dst_front - front_field.unsqueeze(1)
    gather_score = 18.0 + 6.0 * torch.log1p(src_send.clamp(min=0.0)) + torch.where(gather_gain > 0.5, gather_gain * 0.8, torch.full_like(gather_gain, -35.0))
    def_gain = dst_def - def_field.unsqueeze(1)
    gather_score = gather_score + torch.where(threat_exists.unsqueeze(1) & (def_gain > 1.0), 160.0 * def_w + def_gain * 2.5 + 8.0 * torch.log1p(src_send.clamp(min=0.0)), torch.zeros_like(gather_score))
    snipe_gain = dst_snipe - snipe_field.unsqueeze(1)
    gather_score = gather_score + torch.where(snipe_gain > 1.0, 95.0 * snipe_w + snipe_gain * 1.6 + 6.0 * torch.log1p(src_send.clamp(min=0.0)), torch.zeros_like(gather_score))
    is_src_gen = own_gen.unsqueeze(1)
    gather_score = torch.where(is_src_gen & (src_send < 5.0), gather_score - 30.0, gather_score)
    scores = torch.where(src_valid & dst_own & (src_send >= 2.0), gather_score, scores)

    exp_score = (70.0 + torch.clamp(src_send, max=25.0) * 1.2) * exp_w
    scores = torch.where(src_valid & dst_empty, exp_score, scores)

    en_score = 120.0 + dst_ar.clamp(max=80.0) * 1.8 + dst_ecity.float() * 80.0 * city_w
    scores = torch.where(src_valid & dst_enemy & can_beat, en_score, scores)

    nc_score = (200.0 + (src_send - dst_ar).clamp(min=0.0, max=60.0)) * city_w
    scores = torch.where(src_valid & dst_ncity & turn_ge20 & (src_send > dst_ar + 2.0), nc_score, scores)

    thr_dst = _orth_shift_bool(threat)
    scores = torch.where(src_valid & thr_dst & can_beat, torch.full_like(scores, 480.0 * def_w) + dst_ar, scores)

    scores = torch.where(src_valid & dst_egen & can_beat, torch.full_like(scores, 1200.0), scores)

    if noise_scale > 0.0:
        scores = scores + torch.rand_like(scores) * noise_scale
    scores = torch.where(dst_is_lf, scores - 15.0, scores)
    scores = torch.where(src_valid, scores, torch.full_like(scores, -1e9))

    flat_scores = scores.view(B, 4 * N_CELLS)
    best_val, best_idx4 = flat_scores.max(dim=1)
    best_d = best_idx4 // N_CELLS
    best_cell = best_idx4 % N_CELLS
    action_full = (best_d * 2) * N_CELLS + best_cell
    return torch.where(best_val > -1e8, action_full, torch.full_like(action_full, NOOP_ACTION))


@torch.no_grad()
def tactical_bot_gpu(
    env: GeneralsGPUEnv,
    faction_id: int,
    noise_scale: float = 1.2,
    style: int = 0,
) -> torch.Tensor:
    """High-Elo fair-FoW tactical specialist bot suite (styles 0..5):
    0: timing_border_hedge  (25-turn timing pushes, refuses blank expansion during combat)
    1: lance_gather_snipe   (pools multiple cities/interior stacks -> long-range general snipe)
    2: aggro17_rush         (holds until 17 army, spears straight out, wave-2 follow-up at turn 25)
    3: half_split_defender  (uses 50% splits from general/cities to keep garrisons, wide defense)
    4: vulture_chain_hunter (tracks public -30+ army drops, traces 1-chains to enemy generals)
    5: safe_city_timing     (late safe neutral cities, splits to guard cities, targets enemy cities)
    """
    B = env.B
    dev = env.device
    ow = env.owner.view(B, H, W)
    ar = env.army.view(B, H, W).float()
    tt = env.tile_type.view(B, H, W)
    p_alive = env.alive[:, faction_id].view(B, 1, 1)

    own = (ow == faction_id) & p_alive
    vis = F.max_pool2d(own.float().unsqueeze(1), kernel_size=3, stride=1, padding=1).squeeze(1) > 0.5
    passable = tt != MOUNTAIN
    pf_mask = passable.float()
    is_city = tt == CITY
    is_gen = tt == GENERAL
    is_neutral = ow < 0
    is_enemy = (ow >= 0) & (ow != faction_id)
    vis_enemy = vis & is_enemy
    vis_egen = vis_enemy & is_gen
    vis_ecity = vis_enemy & is_city
    vis_ncity = vis & is_neutral & is_city
    vis_empty = vis & is_neutral & (tt == EMPTY)

    # Persistent fair memory
    mf = env.mem_flags[:, faction_id].view(B, H, W)
    mo = env.mem_eowner[:, faction_id].view(B, H, W)
    mem_exp = (mf & MEM_EXPLORED) != 0
    mem_kg = (mf & MEM_KNOWN_EGEN) != 0
    mem_kc = (mf & MEM_KNOWN_CITY) != 0

    # Public leaderboard vulnerability (recent -30+ army drop OR weaker than me)
    my_ar_tot = env.f_army[:, faction_id].clamp(min=0).float().view(B, 1, 1)
    eo_idx = ow.clamp(min=0, max=N_FACTIONS - 1).to(torch.int64).view(B, N_CELLS)
    mo_idx = mo.clamp(min=0, max=N_FACTIONS - 1).to(torch.int64).view(B, N_CELLS)
    eo_dropped = (env.drop_timer > 0).gather(1, eo_idx).view(B, H, W)
    mo_dropped = (env.drop_timer > 0).gather(1, mo_idx).view(B, H, W)
    eo_army_tot = env.f_army.float().gather(1, eo_idx).view(B, H, W)
    vis_vuln = vis_enemy & (eo_dropped | (eo_army_tot < my_ar_tot * 0.90))
    mem_vuln_gen = mem_kg & mo_dropped

    # 25-turn timing window (half_turn % 50 in [38..49])
    ht = env.half_turn
    ht_mod = ht % 50
    in_timing = ((ht_mod >= 38) | (ht_mod == 0)).view(B, 1, 1, 1)
    in_combat = vis_enemy.any(dim=(1, 2), keepdim=True).unsqueeze(1)

    # Threat defense field (wider Manhattan=5 for defender style 3)
    own_gen = own & is_gen
    own_city = own & is_city
    gen_ar = (ar * own_gen.float()).sum(dim=(1, 2), keepdim=True)
    def_rad = 5 if style in (3, 5) else 4
    def_w = 1.65 if style == 3 else (1.35 if style == 5 else 1.05)
    gen_reach = own_gen.float()
    for _ in range(def_rad):
        gen_reach = torch.maximum(gen_reach, _orth_max(gen_reach))
    threat = vis_enemy & (gen_reach > 0.5) & (ar >= torch.clamp(gen_ar * 0.30, min=2.0))
    threat_exists = threat.any(dim=(1, 2), keepdim=True)
    def_field = torch.where(threat, torch.full_like(ar, 150.0 * def_w), torch.zeros_like(ar))
    def_field = torch.where(own_gen & threat_exists, torch.maximum(def_field, torch.full_like(ar, 125.0 * def_w)), def_field)
    for _ in range(8):
        def_field = torch.maximum(def_field, _orth_max(def_field) * 0.87) * pf_mask

    # Long-range snipe field (24 steps propagation over known/visible enemy generals)
    snipe_w = 1.60 if style in (1, 4) else (1.25 if style == 2 else 1.0)
    snipe_target = vis_egen | (mem_kg & (~vis))
    snipe_base = torch.where(
        vis_egen,
        torch.full_like(ar, 260.0 * snipe_w),
        torch.where(
            mem_vuln_gen,
            torch.full_like(ar, 240.0 * snipe_w),
            torch.where(snipe_target, torch.full_like(ar, 190.0 * snipe_w), torch.zeros_like(ar)),
        ),
    )
    snipe_field = snipe_base
    if snipe_target.any():
        for _ in range(24):
            snipe_field = torch.maximum(snipe_field, _orth_max(snipe_field) * 0.89) * pf_mask

    # Lancing / multi-city army pooling field: pull interior cities & 3+ stacks into strongest forward army!
    own_f = own.float()
    own_max_ar = (ar * own_f).amax(dim=(1, 2), keepdim=True)
    # Prefer pooling onto a strong tile near the front (or largest stack if gathering up)
    non_own_pass = passable & (~own)
    frontier = own & _orth_shift_bool(non_own_pass).any(dim=1)
    is_spearhead = own & (ar >= torch.clamp(own_max_ar * 0.90, min=4.0))
    spear_seed = torch.where(is_spearhead, ar.clamp(max=120.0) + frontier.float() * 40.0, torch.zeros_like(ar))
    if style == 1:
        # Strong pooling across whole empire toward spearhead (even from multiple cities!)
        pool_field = spear_seed * 1.4
        for _ in range(20):
            pool_field = torch.maximum(pool_field, _orth_max(pool_field) * 0.89) * (own_f + ((~own) & passable).float() * 0.05)
    else:
        pool_field = torch.zeros_like(ar)

    # Standard frontier / unexplored / known-city attraction field
    city_w = 1.30 if style == 5 else (0.80 if style in (1, 2) else 1.0)
    front_field = (
        frontier.float() * 60.0
        + ((~mem_exp) & passable).float() * (22.0 if style == 2 else 14.0)
        + (mem_kc & (~own)).float() * (18.0 * city_w)
        + (vis_enemy & (ar <= 1.5)).float() * (34.0 if style == 4 else 10.0)
    )
    for _ in range(18):
        front_field = torch.maximum(front_field, _orth_max(front_field) * 0.86) * (own_f + ((~own) & passable).float() * 0.15)

    # Enemy 1-chain breadcrumb & high-army trace (style 4 specializes in tracing generals)
    is_e_chain1 = vis_enemy & (ar <= 1.5)
    is_e_big = vis_enemy & (ar >= 5.0)
    chain_w = 1.6 if style == 4 else 1.0

    dst_pass = _orth_shift_bool(passable)
    dst_own = _orth_shift_bool(own)
    dst_enemy = _orth_shift_bool(vis_enemy)
    dst_egen = _orth_shift_bool(vis_egen)
    dst_ecity = _orth_shift_bool(vis_ecity)
    dst_ncity = _orth_shift_bool(vis_ncity)
    dst_empty = _orth_shift_bool(vis_empty)
    dst_vuln = _orth_shift_bool(vis_vuln)
    dst_e_chain1 = _orth_shift_bool(is_e_chain1)
    dst_e_big = _orth_shift_bool(is_e_big)
    dst_ar = _orth_shift_float(ar, pad_val=1e6)
    dst_def = _orth_shift_float(def_field, pad_val=0.0)
    dst_snipe = _orth_shift_float(snipe_field, pad_val=0.0)
    dst_pool = _orth_shift_float(pool_field, pad_val=0.0)
    dst_front = _orth_shift_float(front_field, pad_val=0.0)

    src_ar = ar.unsqueeze(1)
    src_send_full = src_ar - 1.0
    src_valid = (own & (ar > 1.5)).unsqueeze(1) & dst_pass
    can_beat_full = src_send_full > dst_ar

    # Anti-backtrack (don't waste steps revisiting last_from)
    lf_idx = env.last_from[:, faction_id].to(torch.int64)
    lf_map = torch.zeros((B, N_CELLS), dtype=torch.float32, device=dev)
    lf_map.scatter_(1, lf_idx.clamp(min=0).unsqueeze(1), (lf_idx >= 0).unsqueeze(1).float())
    dst_is_lf = _orth_shift_bool((lf_map > 0.5).view(B, H, W))

    is_src_gen = own_gen.unsqueeze(1)
    is_src_city = own_city.unsqueeze(1)
    scores = torch.full((B, 4, H, W), -1e9, dtype=torch.float32, device=dev)

    # Friendly gather / lance pooling
    gather_gain = dst_front - front_field.unsqueeze(1)
    gather_score = 18.0 + 6.0 * torch.log1p(src_send_full.clamp(min=0.0)) + torch.where(
        gather_gain > 0.5, gather_gain * 0.85, torch.full_like(gather_gain, -38.0)
    )
    if style == 1:
        # Pool multiple cities/interior stacks into spearhead BEFORE launching snipe when under 40 army
        has_known_egen_b = snipe_target.any(dim=(1, 2), keepdim=True).unsqueeze(1)
        need_pool = (own_max_ar.unsqueeze(1) < 42.0) | (~has_known_egen_b)
        pool_gain = dst_pool - pool_field.unsqueeze(1)
        # Prioritize pooling from own cities & interior stacks >= 6 without draining spearhead itself
        not_spear = (~is_spearhead).unsqueeze(1)
        gather_score = gather_score + torch.where(
            need_pool & not_spear & (src_send_full >= 5.0) & (pool_gain > 1.0),
            78.0 + pool_gain * 1.4 + 10.0 * torch.log1p(src_send_full.clamp(min=0.0)),
            torch.zeros_like(gather_score),
        )
        # When spearhead IS big enough and enemy general known, charge straight down snipe_field!
        snipe_gain = dst_snipe - snipe_field.unsqueeze(1)
        ready_charge = own_max_ar.unsqueeze(1) >= 24.0
        gather_score = gather_score + torch.where(
            ready_charge & (snipe_gain > 0.5),
            160.0 + snipe_gain * 2.2 + 10.0 * torch.log1p(src_send_full.clamp(min=0.0)),
            torch.zeros_like(gather_score),
        )
    else:
        snipe_gain = dst_snipe - snipe_field.unsqueeze(1)
        gather_score = gather_score + torch.where(
            snipe_gain > 1.0,
            105.0 * snipe_w + snipe_gain * 1.7 + 7.0 * torch.log1p(src_send_full.clamp(min=0.0)),
            torch.zeros_like(gather_score),
        )

    def_gain = dst_def - def_field.unsqueeze(1)
    gather_score = gather_score + torch.where(
        threat_exists.unsqueeze(1) & (def_gain > 0.8),
        190.0 * def_w + def_gain * 2.8 + 8.0 * torch.log1p(src_send_full.clamp(min=0.0)),
        torch.zeros_like(gather_score),
    )
    # Don't drain general empty if tiny
    gather_score = torch.where(is_src_gen & (src_send_full < 5.0), gather_score - 35.0, gather_score)
    scores = torch.where(src_valid & dst_own & (src_send_full >= 2.0), gather_score, scores)

    # Empty neutral expansion (style 0 refuses blank expansion during close combat!)
    exp_base = 72.0 + torch.clamp(src_send_full, max=25.0) * 1.15
    if style == 0:
        exp_base = torch.where(in_combat, exp_base - 48.0, exp_base)
    elif style == 2:
        # Aggro-17 rush: early blind spear probe between half_turn 33..58
        in_rush = ((ht >= 33) & (ht <= 58)).view(B, 1, 1, 1)
        exp_base = torch.where(in_rush, exp_base + 55.0 + torch.clamp(src_send_full, max=22.0) * 2.0, exp_base)
    scores = torch.where(src_valid & dst_empty, exp_base, scores)

    # Enemy tile capture (timing push + vulnerability + 1-chain breadcrumb tracing + enemy city priority)
    en_score = 128.0 + dst_ar.clamp(max=80.0) * 1.8 + dst_ecity.float() * 115.0 * city_w
    en_score = en_score + dst_vuln.float() * (65.0 if style == 4 else 25.0)
    en_score = en_score + dst_e_chain1.float() * (42.0 * chain_w) + dst_e_big.float() * (18.0 * chain_w)
    if style == 0:
        en_score = en_score + in_timing.float() * 55.0
    elif style == 1:
        # Also march through enemy tiles along snipe_field when spearhead is ready!
        snipe_gain_e = dst_snipe - snipe_field.unsqueeze(1)
        en_score = en_score + torch.where(
            (own_max_ar.unsqueeze(1) >= 24.0) & (snipe_gain_e > 0.5),
            120.0 + snipe_gain_e * 2.0,
            torch.zeros_like(en_score),
        )
    scores = torch.where(src_valid & dst_enemy & can_beat_full, en_score, scores)

    # Neutral city capture (timing & safety discipline)
    nc_turn_ok = (ht >= 44).view(B, 1, 1, 1) if style == 5 else (ht >= 26).view(B, 1, 1, 1)
    nc_margin = 6.0 if style == 5 else 2.5
    nc_safe = (~threat_exists.unsqueeze(1)) if style == 5 else torch.ones_like(nc_turn_ok)
    nc_score = (205.0 + (src_send_full - dst_ar).clamp(min=0.0, max=60.0)) * city_w
    scores = torch.where(src_valid & dst_ncity & nc_turn_ok & nc_safe & (src_send_full > dst_ar + nc_margin), nc_score, scores)

    # Threat intercept kill (high priority for ALL styles, highest for defender 3)
    thr_dst = _orth_shift_bool(threat)
    scores = torch.where(src_valid & thr_dst & can_beat_full, torch.full_like(scores, 520.0 * def_w) + dst_ar, scores)

    # Lethal enemy general strike (always full-send!)
    is_lethal_egen = src_valid & dst_egen & can_beat_full
    scores = torch.where(is_lethal_egen, torch.full_like(scores, 1500.0), scores)

    if noise_scale > 0.0:
        scores = scores + torch.rand_like(scores) * noise_scale
    scores = torch.where(dst_is_lf, scores - 18.0, scores)
    scores = torch.where(src_valid, scores, torch.full_like(scores, -1e9))

    # Aggro-17 hold phase: wait on general until army >= 17 before half_turn 34
    if style == 2:
        hold_mask = (ht < 34) & (gen_ar.squeeze(-1).squeeze(-1) < 17.0)
    else:
        hold_mask = torch.zeros((B,), dtype=torch.bool, device=dev)

    flat_scores = scores.view(B, 4 * N_CELLS)
    best_val, best_idx4 = flat_scores.max(dim=1)
    best_d = best_idx4 // N_CELLS
    best_cell = best_idx4 % N_CELLS

    # Smart 50% half-split decision (defend general/cities & split stacks for dual-prong pressure!)
    mar = torch.arange(B, device=dev)
    src_ow_is_gen = is_src_gen.view(B, N_CELLS)[mar, best_cell]
    src_ow_is_city = is_src_city.view(B, N_CELLS)[mar, best_cell]
    src_best_ar = ar.view(B, N_CELLS)[mar, best_cell]
    best_is_lethal = is_lethal_egen.view(B, 4 * N_CELLS)[mar, best_idx4]
    best_is_thr_kill = (src_valid & thr_dst & can_beat_full).view(B, 4 * N_CELLS)[mar, best_idx4]
    best_is_ncity = (src_valid & dst_ncity).view(B, 4 * N_CELLS)[mar, best_idx4]
    best_is_dst_own = dst_own.view(B, 4 * N_CELLS)[mar, best_idx4]

    if style == 3:
        # Garrison defender: split 50% when leaving general (>=6), cities (>=10), or big stacks (>=18)
        want_split = (
            ((src_ow_is_gen & (src_best_ar >= 6.0)) | (src_ow_is_city & (src_best_ar >= 10.0)) | (src_best_ar >= 18.0))
            & (~best_is_lethal)
            & (~best_is_thr_kill)
            & (~best_is_ncity)
        )
    elif style == 5:
        # Safe city-timing: split 50% when expanding/moving out from general (>=8) or cities (>=12)
        want_split = (
            ((src_ow_is_gen & (src_best_ar >= 8.0)) | (src_ow_is_city & (src_best_ar >= 12.0)))
            & (~best_is_lethal)
            & (~best_is_thr_kill)
            & (~best_is_ncity)
        )
    elif style == 0:
        # Timing balanced: occasionally leave half behind on general (>=10) when not in combat
        want_split = (
            src_ow_is_gen
            & (src_best_ar >= 10.0)
            & (~best_is_lethal)
            & (~best_is_thr_kill)
            & (~best_is_ncity)
            & (~best_is_dst_own)
        )
    else:
        want_split = torch.zeros((B,), dtype=torch.bool, device=dev)

    # Ensure split still sends > 0 and doesn't lose against an adjacent enemy if attacking
    dst_best_ar = dst_ar.view(B, 4 * N_CELLS)[mar, best_idx4]
    dst_best_enemy = dst_enemy.view(B, 4 * N_CELLS)[mar, best_idx4]
    half_send = (src_best_ar.to(torch.int32) >> 1).float()
    split_ok = want_split & (half_send >= 1.0) & ((~dst_best_enemy) | (half_send > dst_best_ar))

    action = (best_d * 2 + split_ok.to(torch.int64)) * N_CELLS + best_cell
    action = torch.where(hold_mask, torch.full_like(action, NOOP_ACTION), action)
    return torch.where(best_val > -1e8, action, torch.full_like(action, NOOP_ACTION))
