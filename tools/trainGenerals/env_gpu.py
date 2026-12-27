"""Pure PyTorch GPU-vectorized 24x24 6-player FFA Generals.io environment."""

from collections import deque
import itertools
import math
import numpy as np
import torch
import torch.nn.functional as F

H = 24
W = 24
N_CELLS = H * W
N_FACTIONS = 6
MAX_STEPS = 800

EMPTY = 0
MOUNTAIN = 1
CITY = 2
GENERAL = 3

NOOP_ACTION = 8 * N_CELLS  # 4608
N_ACTIONS = NOOP_ACTION + 1  # 4609
OBS_CHANNELS = 16

# Direction deltas (dy, dx): 0=N, 1=E, 2=S, 3=W
DY = (-1, 0, 1, 0)
DX = (0, 1, 0, -1)


def _manhattan(a: int, b: int) -> int:
    return abs((a % W) - (b % W)) + abs((a // W) - (b // W))


def _generate_one_map(rng: np.random.Generator):
    target_mountains = int(round(N_CELLS * 0.18))
    target_cities = max(8, int(N_CELLS * 0.025))
    for attempt in range(50):
        tt = np.zeros(N_CELLS, dtype=np.int8)
        ca = np.zeros(N_CELLS, dtype=np.int16)
        gens = np.full(N_FACTIONS, -1, dtype=np.int64)

        m_list = []
        tries = 0
        while len(m_list) < target_mountains and tries < target_mountains * 8:
            tries += 1
            if m_list and rng.random() < 0.30:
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

        min_dist = 8 if attempt <= 15 else 6
        gens_ok = True
        for p in range(N_FACTIONS):
            placed = False
            for _ in range(300):
                idx = int(rng.integers(0, N_CELLS))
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
        if passable == 0 or vis.sum() / passable < 0.88:
            continue

        unreachable = (~vis) & (tt != MOUNTAIN)
        tt[unreachable] = MOUNTAIN
        ca[unreachable] = 0
        return tt, gens, ca

    # Guaranteed open fallback
    tt = np.zeros(N_CELLS, dtype=np.int8)
    ca = np.zeros(N_CELLS, dtype=np.int16)
    gens = np.array([2 * W + 2, 2 * W + 11, 2 * W + 21, 21 * W + 2, 21 * W + 11, 21 * W + 21], dtype=np.int64)
    for g in gens:
        tt[g] = GENERAL
    return tt, gens, ca


def _build_d4_perms(device: torch.device) -> torch.Tensor:
    base = np.arange(N_CELLS, dtype=np.int64).reshape(H, W)
    perms = []
    for k in range(4):
        rot = np.rot90(base, k)
        perms.append(rot.reshape(-1).copy())
        perms.append(np.fliplr(rot).reshape(-1).copy())
    return torch.from_numpy(np.stack(perms, axis=0)).to(device)


def _orth_shift_bool(t: torch.Tensor) -> torch.Tensor:
    """Shift (B, H, W) bool tensor so channel d holds neighbor in direction d (N,E,S,W)."""
    pad = F.pad(t.float(), (1, 1, 1, 1), value=0.0) > 0.5
    n = pad[:, :-2, 1:-1]
    e = pad[:, 1:-1, 2:]
    s = pad[:, 2:, 1:-1]
    w = pad[:, 1:-1, :-2]
    return torch.stack((n, e, s, w), dim=1)


def _orth_shift_float(t: torch.Tensor, pad_val: float = 0.0) -> torch.Tensor:
    """Shift (B, H, W) float tensor so channel d holds neighbor in direction d (N,E,S,W)."""
    pad = F.pad(t, (1, 1, 1, 1), value=pad_val)
    n = pad[:, :-2, 1:-1]
    e = pad[:, 1:-1, 2:]
    s = pad[:, 2:, 1:-1]
    w = pad[:, 1:-1, :-2]
    return torch.stack((n, e, s, w), dim=1)


def _orth_max(t: torch.Tensor) -> torch.Tensor:
    """Max over 4 orthogonal neighbors (B, H, W)."""
    pad = F.pad(t, (1, 1, 1, 1), value=0.0)
    m = torch.maximum(pad[:, :-2, 1:-1], pad[:, 2:, 1:-1])
    m = torch.maximum(m, pad[:, 1:-1, :-2])
    m = torch.maximum(m, pad[:, 1:-1, 2:])
    return m


class GeneralsGPUEnv:
    def __init__(self, num_envs: int, device: torch.device, bank_size: int = 1024, seed: int = 42):
        self.B = num_envs
        self.device = device
        self.ar = torch.arange(num_envs, device=device)

        rng = np.random.default_rng(seed)
        tts, gens_list, cas = [], [], []
        for _ in range(bank_size):
            tt, g, ca = _generate_one_map(rng)
            tts.append(tt)
            gens_list.append(g)
            cas.append(ca)
        self.bank_size = bank_size
        self.bank_tt = torch.from_numpy(np.stack(tts, axis=0)).to(device=device, dtype=torch.int8)
        self.bank_gens = torch.from_numpy(np.stack(gens_list, axis=0)).to(device=device, dtype=torch.int64)
        self.bank_ca = torch.from_numpy(np.stack(cas, axis=0)).to(device=device, dtype=torch.int16)

        self.d4_perms = _build_d4_perms(device)  # (8, 576)
        # Inverse lookup for D4 remapping of general indices
        inv = np.zeros((8, N_CELLS), dtype=np.int64)
        d4_np = self.d4_perms.cpu().numpy()
        for k in range(8):
            inv[k, d4_np[k]] = np.arange(N_CELLS, dtype=np.int64)
        self.d4_inv = torch.from_numpy(inv).to(device)

        self.f_perms = torch.tensor(list(itertools.permutations(range(N_FACTIONS))), dtype=torch.int64, device=device)

        # Precompute neighbor index table (N_CELLS, 4) -> dst idx (-1 if OOB)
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
        self.dst_lut_safe = self.dst_lut.clamp(min=0)

        # Live environment state in VRAM
        self.tile_type = torch.zeros((self.B, N_CELLS), dtype=torch.int8, device=device)
        self.owner = torch.full((self.B, N_CELLS), -1, dtype=torch.int8, device=device)
        self.army = torch.zeros((self.B, N_CELLS), dtype=torch.int32, device=device)
        self.alive = torch.ones((self.B, N_FACTIONS), dtype=torch.bool, device=device)
        self.gen_idx = torch.zeros((self.B, N_FACTIONS), dtype=torch.int64, device=device)
        self.half_turn = torch.zeros((self.B,), dtype=torch.int32, device=device)
        self.last_from = torch.full((self.B, N_FACTIONS), -1, dtype=torch.int64, device=device)
        self.last_to = torch.full((self.B, N_FACTIONS), -1, dtype=torch.int64, device=device)
        self.elim_rank = torch.zeros((self.B, N_FACTIONS), dtype=torch.int32, device=device)
        self.f_army = torch.ones((self.B, N_FACTIONS), dtype=torch.int32, device=device)
        self.f_land = torch.ones((self.B, N_FACTIONS), dtype=torch.int32, device=device)
        self.f_cities = torch.ones((self.B, N_FACTIONS), dtype=torch.int32, device=device)

        self.reset_all()

    def reset_all(self, deterministic_offset: int = -1) -> None:
        mask = torch.ones((self.B,), dtype=torch.bool, device=self.device)
        self.reset_masked(mask, deterministic_offset=deterministic_offset)

    def reset_masked(self, mask: torch.Tensor, deterministic_offset: int = -1) -> None:
        idxs = mask.nonzero(as_tuple=False).squeeze(-1)
        m = int(idxs.numel())
        if m == 0:
            return
        if deterministic_offset >= 0:
            map_ids = (torch.arange(m, device=self.device) + deterministic_offset) % self.bank_size
            d4_ids = torch.zeros((m,), dtype=torch.int64, device=self.device)
            fp_ids = torch.zeros((m,), dtype=torch.int64, device=self.device)
        else:
            map_ids = torch.randint(0, self.bank_size, (m,), device=self.device)
            d4_ids = torch.randint(0, 8, (m,), device=self.device)
            fp_ids = torch.randint(0, 720, (m,), device=self.device)

        perm = self.d4_perms[d4_ids]  # (m, 576)
        inv_perm = self.d4_inv[d4_ids]  # (m, 576)
        tt = self.bank_tt[map_ids].gather(1, perm)
        ca = self.bank_ca[map_ids].gather(1, perm).to(torch.int32)
        orig_gens = self.bank_gens[map_ids]  # (m, 6)
        rot_gens = inv_perm.gather(1, orig_gens)  # (m, 6)
        fperm = self.f_perms[fp_ids]  # (m, 6)
        new_gens = rot_gens.gather(1, fperm)  # (m, 6)

        ow = torch.full((m, N_CELLS), -1, dtype=torch.int8, device=self.device)
        ar = ca.clone()
        mar = torch.arange(m, device=self.device)
        for p in range(N_FACTIONS):
            gp = new_gens[:, p]
            ow[mar, gp] = p
            ar[mar, gp] = 1

        self.tile_type[idxs] = tt
        self.owner[idxs] = ow
        self.army[idxs] = ar
        self.alive[idxs] = True
        self.gen_idx[idxs] = new_gens
        self.half_turn[idxs] = 0
        self.last_from[idxs] = -1
        self.last_to[idxs] = -1
        self.elim_rank[idxs] = 0
        self.f_army[idxs] = 1
        self.f_land[idxs] = 1
        self.f_cities[idxs] = 1

    def _recompute_stats(self) -> None:
        ow = self.owner
        ar = self.army.to(torch.int32)
        is_c = (self.tile_type == CITY) | (self.tile_type == GENERAL)
        for p in range(N_FACTIONS):
            m = ow == p
            self.f_land[:, p] = m.sum(dim=1, dtype=torch.int32)
            self.f_army[:, p] = (ar * m).sum(dim=1, dtype=torch.int32)
            self.f_cities[:, p] = (m & is_c).sum(dim=1, dtype=torch.int32)

    def potential(self) -> torch.Tensor:
        a = torch.log1p(self.f_army.clamp(min=0).float())
        l = torch.log1p(self.f_land.clamp(min=0).float())
        c = self.f_cities.clamp(min=0).float()
        return (0.04 * a + 0.06 * l + 0.15 * c) * self.alive.float()

    @torch.no_grad()
    def step(self, actions_all: torch.Tensor):
        """Step all B envs with actions_all (B, 6) int64. Auto-resets done envs AFTER computing events."""
        B = self.B
        ar = self.ar
        self.half_turn += 1

        city_tick = (self.half_turn % 2) == 0
        land_tick = (self.half_turn % 50) == 0
        owned_any = self.owner >= 0
        is_prod = (self.tile_type == CITY) | (self.tile_type == GENERAL)
        grow = owned_any & (land_tick[:, None] | (city_tick[:, None] & is_prod))
        self.army += grow.to(torch.int32)

        perm_ids = torch.randint(0, 720, (B,), device=self.device)
        order = self.f_perms[perm_ids]  # (B, 6)

        kills = torch.zeros((B, N_FACTIONS), dtype=torch.float32, device=self.device)
        city_caps = torch.zeros((B, N_FACTIONS), dtype=torch.float32, device=self.device)
        died = torch.zeros((B, N_FACTIONS), dtype=torch.bool, device=self.device)

        for slot in range(N_FACTIONS):
            p = order[:, slot]  # (B,)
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

            # Deduct from source
            self.army[ar, src] = src_ar - send

            # Resolve destination
            is_friendly = dst_ow.to(torch.int64) == p
            capture = valid & (~is_friendly) & (send > dst_ar)
            hold_loss = valid & (~is_friendly) & (send <= dst_ar)
            merge = valid & is_friendly

            new_dst_ar = dst_ar.clone()
            new_dst_ar = torch.where(merge, dst_ar + send, new_dst_ar)
            new_dst_ar = torch.where(capture, send - dst_ar, new_dst_ar)
            new_dst_ar = torch.where(hold_loss, dst_ar - send, new_dst_ar)
            self.army[ar, dst] = new_dst_ar

            new_dst_ow = torch.where(capture, p.to(torch.int8), dst_ow)
            self.owner[ar, dst] = new_dst_ow

            # Update last_from / last_to
            cur_lf = self.last_from[ar, p]
            cur_lt = self.last_to[ar, p]
            self.last_from[ar, p] = torch.where(valid, src, cur_lf)
            self.last_to[ar, p] = torch.where(valid, dst, cur_lt)

            # City captures (neutral or enemy non-general city) — branchless GPU update
            cap_city = capture & (dst_tt == CITY)
            city_caps.scatter_add_(1, p.unsqueeze(1), cap_city.unsqueeze(1).float())

            # General eliminations — branchless GPU update
            kill_mask = capture & (dst_tt == GENERAL) & (dst_ow >= 0) & (dst_ow.to(torch.int64) != p)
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

        self._recompute_stats()
        alive_cnt = self.alive.sum(dim=1)
        done = (alive_cnt <= 1) | (self.half_turn >= MAX_STEPS)

        # Compute final rankings for done envs (1 = winner, 6 = first eliminated)
        won = torch.zeros((B, N_FACTIONS), dtype=torch.bool, device=self.device)
        ranks = self.elim_rank.clone()
        if done.any():
            d_envs = ar[done]
            score = (
                self.alive[d_envs].to(torch.int64) * 10_000_000_000
                + self.f_army[d_envs].to(torch.int64) * 1000
                + self.f_land[d_envs].to(torch.int64)
            )
            best_f = score.argmax(dim=1)
            won[d_envs, best_f] = True
            # Assign ranks 1..N_alive to still-alive factions at done
            still_alive = self.alive[d_envs]
            order_desc = score.argsort(dim=1, descending=True)
            rank_vals = torch.arange(1, N_FACTIONS + 1, device=self.device, dtype=torch.int32).unsqueeze(0).expand_as(order_desc)
            assigned = torch.zeros_like(ranks[d_envs])
            assigned.scatter_(1, order_desc, rank_vals)
            ranks[d_envs] = torch.where(still_alive, assigned, ranks[d_envs])

        events = {
            "kills": kills,
            "city_caps": city_caps,
            "died": died,
            "won": won,
            "done": done,
            "ranks": ranks,
            "phi": self.potential(),
        }
        return events

    @torch.no_grad()
    def encode_obs(self, faction_id: int, out_dtype: torch.dtype = torch.bfloat16):
        """Returns (obs: (B, 16, 24, 24), valid_mask: (B, 4609) bool) strictly honoring 3x3 Fog of War."""
        B = self.B
        ow = self.owner.view(B, H, W)
        ar = self.army.view(B, H, W).float()
        tt = self.tile_type.view(B, H, W)
        p_alive = self.alive[:, faction_id].view(B, 1, 1)

        own = (ow == faction_id) & p_alive
        vis = F.max_pool2d(own.float().unsqueeze(1), kernel_size=3, stride=1, padding=1).squeeze(1) > 0.5
        unseen = ~vis

        is_mtn = tt == MOUNTAIN
        is_city = tt == CITY
        is_gen = tt == GENERAL
        is_neutral = ow < 0
        is_enemy = (ow >= 0) & (ow != faction_id)

        vis_enemy = vis & is_enemy
        vis_ncity = vis & is_neutral & is_city
        # Under fog, unvisited neutral cities look like mountain obstacles (exact Generals.io rule)
        obs_mtn = is_mtn | (unseen & is_neutral & is_city)

        log_ar = torch.log1p(ar.clamp(min=0.0)) * (1.0 / 6.0)

        lf_idx = self.last_from[:, faction_id]
        lt_idx = self.last_to[:, faction_id]
        lf_mask = torch.zeros((B, N_CELLS), dtype=torch.float32, device=self.device)
        lt_mask = torch.zeros((B, N_CELLS), dtype=torch.float32, device=self.device)
        lf_mask.scatter_(1, lf_idx.clamp(min=0).unsqueeze(1), (lf_idx >= 0).unsqueeze(1).float())
        lt_mask.scatter_(1, lt_idx.clamp(min=0).unsqueeze(1), (lt_idx >= 0).unsqueeze(1).float())

        turn_prog = ((self.half_turn % 50).float() * (1.0 / 50.0)).view(B, 1, 1).expand(B, H, W)
        alive_sum = self.alive.float().sum(dim=1).clamp(min=1.0)
        mean_army = (self.f_army.float() * self.alive.float()).sum(dim=1) / alive_sum
        rel_army = (torch.log1p(self.f_army[:, faction_id].clamp(min=0).float()) - torch.log1p(mean_army.clamp(min=0.0))) * 0.5
        rel_army = rel_army.clamp(-2.0, 2.0).view(B, 1, 1).expand(B, H, W)

        obs = torch.stack((
            own.float(),
            log_ar * own.float(),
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
            lf_mask.view(B, H, W),
            lt_mask.view(B, H, W),
            turn_prog,
            rel_army,
        ), dim=1).to(out_dtype)

        # Build valid_mask (B, 4609)
        passable = ~is_mtn
        dst_pass = _orth_shift_bool(passable)  # (B, 4, H, W)
        src_ok = own & (ar > 1.5)  # integer army >= 2
        valid_dir = src_ok.unsqueeze(1) & dst_pass  # (B, 4, H, W)
        # Repeat each direction for [full, half]
        valid_8 = torch.stack((
            valid_dir[:, 0], valid_dir[:, 0],
            valid_dir[:, 1], valid_dir[:, 1],
            valid_dir[:, 2], valid_dir[:, 2],
            valid_dir[:, 3], valid_dir[:, 3],
        ), dim=1).view(B, NOOP_ACTION)
        noop_col = torch.ones((B, 1), dtype=torch.bool, device=self.device)
        valid_mask = torch.cat((valid_8, noop_col), dim=1)
        return obs, valid_mask


@torch.no_grad()
def heuristic_policy_gpu(env: GeneralsGPUEnv, faction_id: int, noise_scale: float = 2.0) -> torch.Tensor:
    """Fast GPU-vectorized fair-FoW teacher/benchmark bot returning (B,) action indices."""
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

    # Threat defense field: enemies within 3 Manhattan of own general
    own_gen = own & is_gen
    gen_ar = (ar * own_gen.float()).sum(dim=(1, 2), keepdim=True)
    gen_reach = own_gen.float()
    for _ in range(3):
        gen_reach = torch.maximum(gen_reach, _orth_max(gen_reach))
    threat = vis_enemy & (gen_reach > 0.5) & (ar >= torch.clamp(gen_ar * 0.4, min=2.0))
    threat_exists = threat.any(dim=(1, 2), keepdim=True)
    def_field = torch.where(threat, torch.full_like(ar, 120.0), torch.zeros_like(ar))
    def_field = torch.where(own_gen & threat_exists, torch.maximum(def_field, torch.full_like(ar, 100.0)), def_field)
    pf_mask = passable.float()
    for _ in range(5):
        def_field = torch.maximum(def_field, _orth_max(def_field) * 0.85) * pf_mask

    # Enemy general snipe field (visible only)
    vis_egen = vis_enemy & is_gen
    snipe_field = vis_egen.float() * 200.0
    for _ in range(5):
        snipe_field = torch.maximum(snipe_field, _orth_max(snipe_field) * 0.82) * pf_mask

    # Frontier potential field for gathering interior armies
    non_own_pass = passable & (~own)
    adj_non_own = _orth_shift_bool(non_own_pass).any(dim=1)
    frontier = own & adj_non_own
    front_field = frontier.float() * 60.0
    own_f = own.float()
    for _ in range(8):
        front_field = torch.maximum(front_field, _orth_max(front_field) * 0.84) * own_f

    # Neighbor properties (B, 4, H, W)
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

    # Anti-backtrack: discourage moving straight back to last_from (branchless)
    lf_idx = env.last_from[:, faction_id]
    lf_map = torch.zeros((B, N_CELLS), dtype=torch.float32, device=dev)
    lf_map.scatter_(1, lf_idx.clamp(min=0).unsqueeze(1), (lf_idx >= 0).unsqueeze(1).float())
    dst_is_lf = _orth_shift_bool((lf_map > 0.5).view(B, H, W))

    scores = torch.full((B, 4, H, W), -1e9, dtype=torch.float32, device=dev)

    # Friendly gather move
    gather_gain = dst_front - front_field.unsqueeze(1)
    gather_score = 18.0 + 6.0 * torch.log1p(src_send.clamp(min=0.0)) + torch.where(gather_gain > 0.5, gather_gain * 0.8, torch.full_like(gather_gain, -35.0))
    # Encourage pulling big interior stacks to defend / snipe
    def_gain = dst_def - def_field.unsqueeze(1)
    gather_score = gather_score + torch.where(threat_exists.unsqueeze(1) & (def_gain > 1.0), 160.0 + def_gain * 2.5 + 8.0 * torch.log1p(src_send.clamp(min=0.0)), torch.zeros_like(gather_score))
    snipe_gain = dst_snipe - snipe_field.unsqueeze(1)
    gather_score = gather_score + torch.where(snipe_gain > 1.0, 90.0 + snipe_gain * 1.5, torch.zeros_like(gather_score))
    # Don't empty own general completely if under low army unless defending away is better
    is_src_gen = own_gen.unsqueeze(1)
    gather_score = torch.where(is_src_gen & (src_send < 5.0), gather_score - 30.0, gather_score)

    scores = torch.where(src_valid & dst_own & (src_send >= 2.0), gather_score, scores)

    # Empty neutral expansion
    exp_score = 70.0 + torch.clamp(src_send, max=25.0) * 1.2
    scores = torch.where(src_valid & dst_empty, exp_score, scores)

    # Beatable enemy tile
    en_score = 120.0 + dst_ar.clamp(max=80.0) * 1.8 + dst_ecity.float() * 80.0
    scores = torch.where(src_valid & dst_enemy & can_beat, en_score, scores)

    # Neutral city capture (after half-turn 20 with safety margin)
    nc_score = 220.0 + (src_send - dst_ar).clamp(min=0.0, max=60.0)
    scores = torch.where(src_valid & dst_ncity & turn_ge20 & (src_send > dst_ar + 2.0), nc_score, scores)

    # Threat intercept kill
    thr_dst = _orth_shift_bool(threat)
    scores = torch.where(src_valid & thr_dst & can_beat, torch.full_like(scores, 480.0) + dst_ar, scores)

    # Lethal enemy general strike
    scores = torch.where(src_valid & dst_egen & can_beat, torch.full_like(scores, 1200.0), scores)

    if noise_scale > 0.0:
        scores = scores + torch.rand_like(scores) * noise_scale
    scores = torch.where(dst_is_lf, scores - 15.0, scores)
    scores = torch.where(src_valid, scores, torch.full_like(scores, -1e9))

    flat_scores = scores.view(B, 4 * N_CELLS)
    best_val, best_idx4 = flat_scores.max(dim=1)
    best_d = best_idx4 // N_CELLS
    best_cell = best_idx4 % N_CELLS
    # Map direction d (0..3) to full-move channel (2*d)
    action_full = (best_d * 2) * N_CELLS + best_cell
    return torch.where(best_val > -1e8, action_full, torch.full_like(action_full, NOOP_ACTION))
