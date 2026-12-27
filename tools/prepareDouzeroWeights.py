#!/usr/bin/env python3
"""Download official DouZero WP checkpoints and pack into a single FP16 binary for Godot Vulkan Compute."""

import argparse
import json
import os
import struct
import sys
import urllib.request
from collections import Counter

import numpy as np
import torch
from torch import nn

BASE_URL = "https://huggingface.co/palemoky/douzero-baselines/resolve/main/checkpoints/douzero_WP"
CACHE_DIR = ".cache/douzero_WP"
OUT_PATH = "godot/assets/models/douzero_wp_fp16.bin"
ROLES = [
    ("landlord", 373, 502),       # 128 + 373 = 501, padded to 502 (even for FP16 pairs)
    ("landlord_up", 484, 612),    # 128 + 484 = 612
    ("landlord_down", 484, 612),  # 128 + 484 = 612
]

CARD_TO_COL = {
    3: 0, 4: 1, 5: 2, 6: 3, 7: 4, 8: 5, 9: 6, 10: 7,
    11: 8, 12: 9, 13: 10, 14: 11, 17: 12,
}


class LandlordLstmModel(nn.Module):
    def __init__(self):
        super().__init__()
        self.lstm = nn.LSTM(162, 128, batch_first=True)
        self.dense1 = nn.Linear(373 + 128, 512)
        self.dense2 = nn.Linear(512, 512)
        self.dense3 = nn.Linear(512, 512)
        self.dense4 = nn.Linear(512, 512)
        self.dense5 = nn.Linear(512, 512)
        self.dense6 = nn.Linear(512, 1)

    def forward(self, z, x):
        lstm_out, _ = self.lstm(z)
        h = lstm_out[:, -1, :]
        y = torch.cat([h, x], dim=-1)
        y = torch.relu(self.dense1(y))
        y = torch.relu(self.dense2(y))
        y = torch.relu(self.dense3(y))
        y = torch.relu(self.dense4(y))
        y = torch.relu(self.dense5(y))
        return self.dense6(y).squeeze(-1)


class FarmerLstmModel(nn.Module):
    def __init__(self):
        super().__init__()
        self.lstm = nn.LSTM(162, 128, batch_first=True)
        self.dense1 = nn.Linear(484 + 128, 512)
        self.dense2 = nn.Linear(512, 512)
        self.dense3 = nn.Linear(512, 512)
        self.dense4 = nn.Linear(512, 512)
        self.dense5 = nn.Linear(512, 512)
        self.dense6 = nn.Linear(512, 1)

    def forward(self, z, x):
        lstm_out, _ = self.lstm(z)
        h = lstm_out[:, -1, :]
        y = torch.cat([h, x], dim=-1)
        y = torch.relu(self.dense1(y))
        y = torch.relu(self.dense2(y))
        y = torch.relu(self.dense3(y))
        y = torch.relu(self.dense4(y))
        y = torch.relu(self.dense5(y))
        return self.dense6(y).squeeze(-1)


def download_checkpoint(role_name: str) -> str:
    os.makedirs(CACHE_DIR, exist_ok=True)
    path = os.path.join(CACHE_DIR, f"{role_name}.ckpt")
    if os.path.exists(path) and os.path.getsize(path) > 100_000:
        print(f"[cache] {path} ({os.path.getsize(path) / 1024 / 1024:.2f} MB)")
        return path
    url = f"{BASE_URL}/{role_name}.ckpt"
    print(f"[download] {url} -> {path}")
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(req, timeout=120) as resp:
        data = resp.read()
    with open(path, "wb") as f:
        f.write(data)
    print(f"[saved] {path} ({len(data) / 1024 / 1024:.2f} MB)")
    return path


def load_state_dict(path: str):
    raw = torch.load(path, map_location="cpu", weights_only=False)
    if isinstance(raw, dict) and "state_dict" in raw:
        raw = raw["state_dict"]
    return raw


def cards_to_54(cards) -> np.ndarray:
    if not cards:
        return np.zeros(54, dtype=np.float32)
    mat = np.zeros((4, 13), dtype=np.float32)
    jokers = np.zeros(2, dtype=np.float32)
    cnt = Counter(cards)
    for c, n in cnt.items():
        if c < 20:
            col = CARD_TO_COL[c]
            mat[:n, col] = 1.0
        elif c == 20:
            jokers[0] = 1.0
        elif c == 30:
            jokers[1] = 1.0
    return np.concatenate((mat.flatten("F"), jokers))


def encode_z(action_seq) -> np.ndarray:
    seq = list(action_seq[-15:])
    if len(seq) < 15:
        seq = ([[]] * (15 - len(seq))) + seq
    arr = np.zeros((15, 54), dtype=np.float32)
    for i, mv in enumerate(seq):
        arr[i] = cards_to_54(mv)
    return arr.reshape(5, 162)


def one_hot(val: int, size: int) -> np.ndarray:
    out = np.zeros(size, dtype=np.float32)
    out[val] = 1.0
    return out


def pack_weights(state_dicts: dict, out_path: str) -> None:
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "wb") as f:
        f.write(struct.pack("<4sII", b"DZ16", 1, len(ROLES)))
        for role_name, x_dim, d1_in_pad in ROLES:
            sd = state_dicts[role_name]
            w_ih = sd["lstm.weight_ih_l0"].detach().cpu().numpy().astype(np.float32)
            w_hh = sd["lstm.weight_hh_l0"].detach().cpu().numpy().astype(np.float32)
            b_ih = sd["lstm.bias_ih_l0"].detach().cpu().numpy().astype(np.float32)
            b_hh = sd["lstm.bias_hh_l0"].detach().cpu().numpy().astype(np.float32)
            b_l0 = (b_ih + b_hh).astype(np.float32)
            assert w_ih.shape == (512, 162), f"Unexpected w_ih shape: {w_ih.shape}"
            assert w_hh.shape == (512, 128), f"Unexpected w_hh shape: {w_hh.shape}"
            assert b_l0.shape == (512,), f"Unexpected b_l0 shape: {b_l0.shape}"

            f.write(struct.pack("<II", x_dim, d1_in_pad))
            f.write(w_ih.tobytes(order="C"))
            f.write(w_hh.tobytes(order="C"))
            f.write(b_l0.tobytes(order="C"))

            expected_shapes = [
                ("dense1", (512, 128 + x_dim), d1_in_pad),
                ("dense2", (512, 512), 512),
                ("dense3", (512, 512), 512),
                ("dense4", (512, 512), 512),
                ("dense5", (512, 512), 512),
                ("dense6", (1, 512), 512),
            ]
            for layer_name, shape, in_pad in expected_shapes:
                w = sd[f"{layer_name}.weight"].detach().cpu().numpy().astype(np.float32)
                b = sd[f"{layer_name}.bias"].detach().cpu().numpy().astype(np.float32)
                assert w.shape == shape, f"{role_name} {layer_name}.weight shape {w.shape} != {shape}"
                assert b.shape == (shape[0],), f"{role_name} {layer_name}.bias shape {b.shape}"
                if in_pad > shape[1]:
                    padded = np.zeros((shape[0], in_pad), dtype=np.float32)
                    padded[:, :shape[1]] = w
                    w = padded
                w16 = w.astype("<f2")
                assert w16.shape[1] % 2 == 0
                f.write(w16.tobytes(order="C"))
                f.write(b.astype("<f4").tobytes(order="C"))

    print(f"[packed] {out_path} ({os.path.getsize(out_path) / 1024 / 1024:.3f} MB)")


def verify_fp16_and_dump_ref(state_dicts: dict, ref_path: str) -> None:
    cases = []
    # Construct 3 realistic game snapshots (one per role)
    raw_specs = [
        {
            "role_id": 0,
            "role_name": "landlord",
            "my_hand": [3, 4, 5, 6, 7, 8, 8, 9, 10, 11, 12, 13, 14, 14, 17, 17, 20],
            "other_hand": [3, 3, 4, 4, 5, 6, 7, 7, 9, 10, 10, 11, 12, 13, 14, 17, 30],
            "played": {
                "landlord": [5, 6, 7],
                "landlord_up": [3, 4, 5, 6, 7, 8, 9],
                "landlord_down": [10, 11, 12, 13, 14, 17],
            },
            "last_move_dict": {
                "landlord": [8],
                "landlord_up": [],
                "landlord_down": [11],
            },
            "action_seq": [[3], [5], [7], [], [10], [11], [14], [], [], [8], [11], []],
            "cards_left": {"landlord": 17, "landlord_up": 9, "landlord_down": 8},
            "bomb_num": 1,
            "actions": [
                [], [12], [13], [14], [17], [20],
                [8, 8], [14, 14], [17, 17],
                [3, 4, 5, 6, 7], [4, 5, 6, 7, 8], [5, 6, 7, 8, 9],
                [8, 9, 10, 11, 12], [9, 10, 11, 12, 13], [10, 11, 12, 13, 14],
            ],
        },
        {
            "role_id": 1,
            "role_name": "landlord_up",
            "my_hand": [3, 3, 5, 6, 6, 7, 8, 9, 10, 12, 13, 14, 17, 30],
            "other_hand": [4, 4, 5, 5, 7, 8, 9, 10, 11, 11, 12, 13, 14, 14, 17, 17, 20],
            "played": {
                "landlord": [3, 4, 5, 6, 7, 8],
                "landlord_up": [4, 4, 11],
                "landlord_down": [6, 7, 8, 9, 10, 12],
            },
            "last_move_dict": {
                "landlord": [9, 9],
                "landlord_up": [11, 11],
                "landlord_down": [],
            },
            "action_seq": [[3], [6], [11], [4, 4], [7, 7], [], [9, 9], []],
            "cards_left": {"landlord": 11, "landlord_up": 14, "landlord_down": 6},
            "bomb_num": 0,
            "actions": [
                [], [3, 3], [6, 6], [12], [13], [14], [17], [30],
                [5, 6, 7, 8, 9], [6, 7, 8, 9, 10],
                [3, 3, 5], [6, 6, 7], [14, 17],
                [7, 8, 9, 10], [3], [5],
            ],
        },
        {
            "role_id": 2,
            "role_name": "landlord_down",
            "my_hand": [4, 4, 5, 7, 7, 7, 8, 9, 10, 11, 12, 13, 14, 17, 17, 20, 30],
            "other_hand": [3, 3, 3, 4, 5, 6, 6, 8, 9, 10, 11, 12, 13, 14, 17],
            "played": {
                "landlord": [3, 5, 6, 8, 12],
                "landlord_up": [4, 5, 6, 9, 10],
                "landlord_down": [],
            },
            "last_move_dict": {
                "landlord": [12],
                "landlord_up": [],
                "landlord_down": [],
            },
            "action_seq": [[3], [], [], [5], [6], [], [8], [9], [], [12]],
            "cards_left": {"landlord": 10, "landlord_up": 5, "landlord_down": 17},
            "bomb_num": 2,
            "actions": [
                [], [13], [14], [17], [20], [30], [20, 30],
                [4, 4], [7, 7], [17, 17],
                [7, 7, 7], [7, 7, 7, 4], [7, 7, 7, 5], [7, 7, 7, 8],
                [7, 8, 9, 10, 11], [8, 9, 10, 11, 12], [9, 10, 11, 12, 13],
                [10, 11, 12, 13, 14],
            ],
        },
    ]

    max_err_overall = 0.0
    for spec in raw_specs:
        rname = spec["role_name"]
        rid = spec["role_id"]
        seq = spec["action_seq"]
        last_move = seq[-2] if len(seq[-1]) == 0 else seq[-1]
        my_hc = cards_to_54(spec["my_hand"])
        other_hc = cards_to_54(spec["other_hand"])
        la = cards_to_54(last_move)
        bomb_oh = one_hot(min(spec["bomb_num"], 14), 15)

        if rid == 0:
            x_no_action = np.concatenate([
                my_hc, other_hc, la,
                cards_to_54(spec["played"]["landlord_up"]),
                cards_to_54(spec["played"]["landlord_down"]),
                one_hot(spec["cards_left"]["landlord_up"] - 1, 17),
                one_hot(spec["cards_left"]["landlord_down"] - 1, 17),
                bomb_oh,
            ]).astype(np.float32)
            assert x_no_action.shape == (319,)
            model32 = LandlordLstmModel()
        else:
            tm_key = "landlord_down" if rid == 1 else "landlord_up"
            x_no_action = np.concatenate([
                my_hc, other_hc,
                cards_to_54(spec["played"]["landlord"]),
                cards_to_54(spec["played"][tm_key]),
                la,
                cards_to_54(spec["last_move_dict"]["landlord"]),
                cards_to_54(spec["last_move_dict"][tm_key]),
                one_hot(spec["cards_left"]["landlord"] - 1, 20),
                one_hot(spec["cards_left"][tm_key] - 1, 17),
                bomb_oh,
            ]).astype(np.float32)
            assert x_no_action.shape == (430,)
            model32 = FarmerLstmModel()

        z = encode_z(seq)
        actions = spec["actions"]
        k = len(actions)
        act_mat = np.stack([cards_to_54(a) for a in actions], axis=0).astype(np.float32)
        x_batch = np.concatenate([np.repeat(x_no_action[None, :], k, axis=0), act_mat], axis=1)
        z_batch = np.repeat(z[None, :, :], k, axis=0)

        sd = state_dicts[rname]
        model32.load_state_dict(sd, strict=True)
        model32.eval()
        with torch.no_grad():
            q32 = model32(torch.from_numpy(z_batch), torch.from_numpy(x_batch)).numpy()

        # Simulate packed FP16 dense weights + FP32 LSTM + FP32 biases
        sd16 = {kk: vv.clone() for kk, vv in sd.items()}
        for li in range(1, 7):
            wk = f"dense{li}.weight"
            sd16[wk] = sd16[wk].to(torch.float16).to(torch.float32)
        model16 = LandlordLstmModel() if rid == 0 else FarmerLstmModel()
        model16.load_state_dict(sd16, strict=True)
        model16.eval()
        with torch.no_grad():
            q16 = model16(torch.from_numpy(z_batch), torch.from_numpy(x_batch)).numpy()

        max_err = float(np.max(np.abs(q32 - q16)))
        max_err_overall = max(max_err_overall, max_err)
        am32 = int(np.argmax(q32))
        am16 = int(np.argmax(q16))
        print(f"[verify] {rname}: batch={k} max_fp16_diff={max_err:.6f} argmax32={am32} argmax16={am16} q_range=[{q32.min():.4f}, {q32.max():.4f}]")
        if max_err >= 5e-3:
            raise RuntimeError(f"FP16 diff too large for {rname}: {max_err}")
        if am32 != am16:
            raise RuntimeError(f"Argmax mismatch for {rname}: {am32} != {am16}")

        cases.append({
            "role_id": rid,
            "role_name": rname,
            "z": z.reshape(-1).tolist(),
            "x_no_action": x_no_action.tolist(),
            "actions": actions,
            "actions_flat": act_mat.reshape(-1).tolist(),
            "q_fp32": [float(v) for v in q32],
            "argmax": am32,
        })

    if ref_path:
        os.makedirs(os.path.dirname(ref_path), exist_ok=True)
        with open(ref_path, "w", encoding="utf-8") as f:
            json.dump({"cases": cases}, f)
        print(f"[ref] wrote {ref_path} (max_fp16_diff={max_err_overall:.6f})")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=OUT_PATH)
    parser.add_argument("--dump-ref", default="")
    args = parser.parse_args()

    state_dicts = {}
    for role_name, _, _ in ROLES:
        ckpt_path = download_checkpoint(role_name)
        sd = load_state_dict(ckpt_path)
        print(f"[loaded] {role_name}: keys={list(sd.keys())}")
        state_dicts[role_name] = sd

    pack_weights(state_dicts, args.out)
    verify_fp16_and_dump_ref(state_dicts, args.dump_ref)


if __name__ == "__main__":
    main()
