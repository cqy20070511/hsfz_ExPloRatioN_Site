"""Lightweight U-Net ResNet for Generals.io 24x24 6-player FFA (< 2.5 MiB FP16)."""

import os
import struct
import numpy as np
import torch
from torch import nn
import torch.nn.functional as F

try:
    from env_gpu import OBS_CHANNELS, N_CELLS, NOOP_ACTION
except ImportError:
    from .env_gpu import OBS_CHANNELS, N_CELLS, NOOP_ACTION


class ResBlock(nn.Module):
    def __init__(self, ch: int):
        super().__init__()
        self.conv1 = nn.Conv2d(ch, ch, 3, padding=1, bias=False)
        self.bn1 = nn.BatchNorm2d(ch)
        self.conv2 = nn.Conv2d(ch, ch, 3, padding=1, bias=False)
        self.bn2 = nn.BatchNorm2d(ch)

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        y = F.silu(self.bn1(self.conv1(x)))
        y = self.bn2(self.conv2(y))
        return F.silu(x + y)


class GeneralsUNet(nn.Module):
    def __init__(self, in_ch: int = OBS_CHANNELS, c1: int = 64, c2: int = 96):
        super().__init__()
        self.in_ch = in_ch
        self.c1 = c1
        self.c2 = c2

        self.stem_conv = nn.Conv2d(in_ch, c1, 3, padding=1, bias=False)
        self.stem_bn = nn.BatchNorm2d(c1)

        self.enc1 = ResBlock(c1)
        self.enc2 = ResBlock(c1)
        self.enc3 = ResBlock(c1)

        self.down_conv = nn.Conv2d(c1, c2, 3, stride=2, padding=1, bias=False)
        self.down_bn = nn.BatchNorm2d(c2)

        self.bot1 = ResBlock(c2)
        self.bot2 = ResBlock(c2)
        self.bot3 = ResBlock(c2)
        self.ctx_fc = nn.Linear(c2, c2)

        self.up_conv = nn.Conv2d(c2, c1, 1, bias=False)
        self.up_bn = nn.BatchNorm2d(c1)

        self.dec1 = ResBlock(c1)
        self.dec2 = ResBlock(c1)

        self.pol_conv1 = nn.Conv2d(c1, c1, 3, padding=1, bias=False)
        self.pol_bn1 = nn.BatchNorm2d(c1)
        self.pol_out = nn.Conv2d(c1, 8, 1, bias=True)
        self.noop_fc = nn.Linear(c1, 1)

        # Training-only value head (excluded from FP16 Godot export)
        self.val_fc1 = nn.Linear(c1 * 2, 64)
        self.val_fc2 = nn.Linear(64, 1)

    def forward(self, obs: torch.Tensor):
        x = F.silu(self.stem_bn(self.stem_conv(obs)))
        x = self.enc1(x)
        x = self.enc2(x)
        skip = self.enc3(x)

        b = F.silu(self.down_bn(self.down_conv(skip)))
        b = self.bot1(b)
        b = self.bot2(b)
        b = self.bot3(b)
        g = b.mean(dim=(2, 3))
        b = b + F.silu(self.ctx_fc(g)).unsqueeze(-1).unsqueeze(-1)

        u = self.up_bn(self.up_conv(b))
        u = F.interpolate(u, scale_factor=2.0, mode="nearest")
        d = self.dec1(u + skip)
        d = self.dec2(d)

        p = F.silu(self.pol_bn1(self.pol_conv1(d)))
        move_logits = self.pol_out(p).flatten(1)  # (B, 8*576=4608)
        d_avg = d.mean(dim=(2, 3))
        noop_logit = self.noop_fc(d_avg)  # (B, 1)
        logits = torch.cat((move_logits, noop_logit), dim=1)  # (B, 4609)

        d_max = d.amax(dim=(2, 3))
        v = F.silu(self.val_fc1(torch.cat((d_avg, d_max), dim=1)))
        val = self.val_fc2(v).squeeze(-1)
        return logits, val

    def forward_policy_only(self, obs: torch.Tensor) -> torch.Tensor:
        logits, _ = self.forward(obs)
        return logits


def _fold_conv_bn(conv: nn.Conv2d, bn: nn.BatchNorm2d):
    w = conv.weight.detach().float()
    b = torch.zeros(conv.out_channels, dtype=torch.float32, device=w.device) if conv.bias is None else conv.bias.detach().float()
    mean = bn.running_mean.detach().float()
    var = bn.running_var.detach().float()
    gamma = bn.weight.detach().float()
    beta = bn.bias.detach().float()
    scale = gamma / torch.sqrt(var + bn.eps)
    w_f = w * scale.view(-1, 1, 1, 1)
    b_f = (b - mean) * scale + beta
    return w_f.cpu().numpy().astype("<f2"), b_f.cpu().numpy().astype("<f4")


def count_policy_params(model: GeneralsUNet) -> int:
    total = 0
    for name, p in model.named_parameters():
        if name.startswith("val_"):
            continue
        total += p.numel()
    return total


def export_fp16_bin(model: GeneralsUNet, out_path: str) -> int:
    """Fold BatchNorm into Conv weights and export compact GNET v1 FP16 binary (< 5 MiB)."""
    was_training = model.training
    model.eval()
    os.makedirs(os.path.dirname(out_path), exist_ok=True)

    conv_pairs = [
        ("stem", model.stem_conv, model.stem_bn),
        ("enc1_c1", model.enc1.conv1, model.enc1.bn1),
        ("enc1_c2", model.enc1.conv2, model.enc1.bn2),
        ("enc2_c1", model.enc2.conv1, model.enc2.bn1),
        ("enc2_c2", model.enc2.conv2, model.enc2.bn2),
        ("enc3_c1", model.enc3.conv1, model.enc3.bn1),
        ("enc3_c2", model.enc3.conv2, model.enc3.bn2),
        ("down", model.down_conv, model.down_bn),
        ("bot1_c1", model.bot1.conv1, model.bot1.bn1),
        ("bot1_c2", model.bot1.conv2, model.bot1.bn2),
        ("bot2_c1", model.bot2.conv1, model.bot2.bn1),
        ("bot2_c2", model.bot2.conv2, model.bot2.bn2),
        ("bot3_c1", model.bot3.conv1, model.bot3.bn1),
        ("bot3_c2", model.bot3.conv2, model.bot3.bn2),
        ("up", model.up_conv, model.up_bn),
        ("dec1_c1", model.dec1.conv1, model.dec1.bn1),
        ("dec1_c2", model.dec1.conv2, model.dec1.bn2),
        ("dec2_c1", model.dec2.conv1, model.dec2.bn1),
        ("dec2_c2", model.dec2.conv2, model.dec2.bn2),
        ("pol1", model.pol_conv1, model.pol_bn1),
    ]

    with open(out_path, "wb") as f:
        f.write(struct.pack("<4sIIIII", b"GNET", 1, model.in_ch, model.c1, model.c2, len(conv_pairs) + 3))
        for _name, conv, bn in conv_pairs:
            w16, b32 = _fold_conv_bn(conv, bn)
            oc, ic, kh, kw = w16.shape
            f.write(struct.pack("<IIII", oc, ic, kh, kw))
            f.write(w16.tobytes(order="C"))
            f.write(b32.tobytes(order="C"))

        # ctx_fc (Linear c2 -> c2)
        wc = model.ctx_fc.weight.detach().float().cpu().numpy().astype("<f2")
        bc = model.ctx_fc.bias.detach().float().cpu().numpy().astype("<f4")
        f.write(struct.pack("<IIII", wc.shape[0], wc.shape[1], 1, 1))
        f.write(wc.tobytes(order="C"))
        f.write(bc.tobytes(order="C"))

        # pol_out (Conv 1x1 c1 -> 8)
        wp = model.pol_out.weight.detach().float().cpu().numpy().astype("<f2")
        bp = model.pol_out.bias.detach().float().cpu().numpy().astype("<f4")
        f.write(struct.pack("<IIII", wp.shape[0], wp.shape[1], wp.shape[2], wp.shape[3]))
        f.write(wp.tobytes(order="C"))
        f.write(bp.tobytes(order="C"))

        # noop_fc (Linear c1 -> 1)
        wn = model.noop_fc.weight.detach().float().cpu().numpy().astype("<f2")
        bn = model.noop_fc.bias.detach().float().cpu().numpy().astype("<f4")
        f.write(struct.pack("<IIII", wn.shape[0], wn.shape[1], 1, 1))
        f.write(wn.tobytes(order="C"))
        f.write(bn.tobytes(order="C"))

    if was_training:
        model.train()
    size_bytes = os.path.getsize(out_path)
    if size_bytes >= 5 * 1024 * 1024:
        raise RuntimeError(f"Exported model exceeds 5 MiB: {size_bytes} bytes")
    return size_bytes
