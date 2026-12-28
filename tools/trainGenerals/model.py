"""3-level U-Net + 8x8 Transformer (4 heads) + Asymmetric Privileged Critic
for Generals.io 32x32 8-player FFA (~1.73M policy params, ~3.3 MiB GNET v2 FP16)."""

import os
import struct
import torch
from torch import nn
import torch.nn.functional as F

try:
    from env_gpu import OBS_CHANNELS, CRITIC_CHANNELS
except ImportError:
    from .env_gpu import OBS_CHANNELS, CRITIC_CHANNELS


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


class TransformerBlock8x8(nn.Module):
    def __init__(self, dim: int = 128, n_heads: int = 4, ffn_dim: int = 256):
        super().__init__()
        self.dim = dim
        self.n_heads = n_heads
        self.head_dim = dim // n_heads
        self.pos_emb = nn.Parameter(torch.zeros(1, 64, dim))
        nn.init.trunc_normal_(self.pos_emb, std=0.02)

        self.ln1 = nn.LayerNorm(dim)
        self.qkv = nn.Linear(dim, dim * 3, bias=True)
        self.proj = nn.Linear(dim, dim, bias=True)

        self.ln2 = nn.LayerNorm(dim)
        self.ffn1 = nn.Linear(dim, ffn_dim, bias=True)
        self.ffn2 = nn.Linear(ffn_dim, dim, bias=True)

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        # x: (B, C, 8, 8)
        B, C, H, W = x.shape
        t = x.flatten(2).transpose(1, 2) + self.pos_emb  # (B, 64, C)

        h = self.ln1(t)
        qkv = self.qkv(h).view(B, 64, 3, self.n_heads, self.head_dim).permute(2, 0, 3, 1, 4)
        q, k, v = qkv[0], qkv[1], qkv[2]
        attn = F.scaled_dot_product_attention(q, k, v)  # (B, heads, 64, head_dim)
        attn = attn.transpose(1, 2).contiguous().view(B, 64, C)
        t = t + self.proj(attn)

        h2 = self.ln2(t)
        t = t + self.ffn2(F.silu(self.ffn1(h2)))
        return t.transpose(1, 2).contiguous().view(B, C, H, W)


class GeneralsUNetV2(nn.Module):
    def __init__(
        self,
        in_ch: int = OBS_CHANNELS,
        priv_ch: int = CRITIC_CHANNELS,
        c1: int = 48,
        c2: int = 96,
        c3: int = 128,
        n_heads: int = 4,
        ffn_dim: int = 256,
    ):
        super().__init__()
        self.in_ch = in_ch
        self.priv_ch = priv_ch
        self.c1 = c1
        self.c2 = c2
        self.c3 = c3
        self.n_heads = n_heads
        self.ffn_dim = ffn_dim

        # Encoder 32x32
        self.stem_conv = nn.Conv2d(in_ch, c1, 3, padding=1, bias=False)
        self.stem_bn = nn.BatchNorm2d(c1)
        self.enc1_1 = ResBlock(c1)
        self.enc1_2 = ResBlock(c1)

        # Encoder 16x16
        self.down1_conv = nn.Conv2d(c1, c2, 3, stride=2, padding=1, bias=False)
        self.down1_bn = nn.BatchNorm2d(c2)
        self.enc2_1 = ResBlock(c2)
        self.enc2_2 = ResBlock(c2)

        # Bottleneck 8x8 + 4-head Transformer
        self.down2_conv = nn.Conv2d(c2, c3, 3, stride=2, padding=1, bias=False)
        self.down2_bn = nn.BatchNorm2d(c3)
        self.bot_1 = ResBlock(c3)
        self.bot_2 = ResBlock(c3)
        self.bot_tf = TransformerBlock8x8(dim=c3, n_heads=n_heads, ffn_dim=ffn_dim)

        # Decoder 16x16
        self.up2_conv = nn.Conv2d(c3, c2, 1, bias=False)
        self.up2_bn = nn.BatchNorm2d(c2)
        self.dec2_1 = ResBlock(c2)
        self.dec2_2 = ResBlock(c2)

        # Decoder 32x32
        self.up1_conv = nn.Conv2d(c2, c1, 1, bias=False)
        self.up1_bn = nn.BatchNorm2d(c1)
        self.dec1_1 = ResBlock(c1)

        # Policy Head (8*1024 + NOOP = 8193)
        self.pol_conv1 = nn.Conv2d(c1, c1, 3, padding=1, bias=False)
        self.pol_bn1 = nn.BatchNorm2d(c1)
        self.pol_out = nn.Conv2d(c1, 8, 1, bias=True)
        self.noop_fc = nn.Linear(c1, 1)

        # Training-only Asymmetric Privileged Critic (excluded from FP16 export)
        self.priv_conv1 = nn.Conv2d(priv_ch, 32, 3, stride=2, padding=1, bias=True)
        self.priv_conv2 = nn.Conv2d(32, 64, 3, stride=2, padding=1, bias=True)
        self.priv_conv3 = nn.Conv2d(64, 64, 3, stride=2, padding=1, bias=True)
        self.val_fc1 = nn.Linear(64 * 2 + c1 * 2, 128)
        self.val_fc2 = nn.Linear(128, 1)

    def forward(self, obs: torch.Tensor, priv_obs: torch.Tensor = None):
        x = F.silu(self.stem_bn(self.stem_conv(obs)))
        x = self.enc1_1(x)
        skip1 = self.enc1_2(x)  # (B, 48, 32, 32)

        x2 = F.silu(self.down1_bn(self.down1_conv(skip1)))
        x2 = self.enc2_1(x2)
        skip2 = self.enc2_2(x2)  # (B, 96, 16, 16)

        b = F.silu(self.down2_bn(self.down2_conv(skip2)))
        b = self.bot_1(b)
        b = self.bot_2(b)
        b = self.bot_tf(b)  # (B, 128, 8, 8)

        u2 = self.up2_bn(self.up2_conv(b))
        u2 = F.interpolate(u2, scale_factor=2.0, mode="nearest")
        d2 = self.dec2_1(u2 + skip2)
        d2 = self.dec2_2(d2)  # (B, 96, 16, 16)

        u1 = self.up1_bn(self.up1_conv(d2))
        u1 = F.interpolate(u1, scale_factor=2.0, mode="nearest")
        d1 = self.dec1_1(u1 + skip1)  # (B, 48, 32, 32)

        p = F.silu(self.pol_bn1(self.pol_conv1(d1)))
        move_logits = self.pol_out(p).flatten(1)  # (B, 8192)
        d_avg = d1.mean(dim=(2, 3))
        noop_logit = self.noop_fc(d_avg)  # (B, 1)
        logits = torch.cat((move_logits, noop_logit), dim=1)  # (B, 8193)

        if priv_obs is None:
            return logits, torch.zeros((obs.shape[0],), dtype=torch.float32, device=obs.device)

        with torch.amp.autocast("cuda", enabled=False):
            pv = F.silu(self.priv_conv1(priv_obs.float()))
            pv = F.silu(self.priv_conv2(pv))
            pv = F.silu(self.priv_conv3(pv))
            pv_avg = pv.mean(dim=(2, 3))
            pv_max = pv.amax(dim=(2, 3))
            d_max = d1.float().amax(dim=(2, 3))
            v = F.silu(self.val_fc1(torch.cat((pv_avg, pv_max, d_avg.float(), d_max), dim=1)))
            val = self.val_fc2(v).squeeze(-1)
        return logits, val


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


def _pack_tensor_fp16(t: torch.Tensor) -> bytes:
    return t.detach().float().cpu().numpy().astype("<f2").tobytes(order="C")


def _pack_tensor_fp32(t: torch.Tensor) -> bytes:
    return t.detach().float().cpu().numpy().astype("<f4").tobytes(order="C")


def count_policy_params(model: GeneralsUNetV2) -> int:
    total = 0
    for name, p in model.named_parameters():
        if name.startswith("priv_") or name.startswith("val_"):
            continue
        total += p.numel()
    return total


def export_fp16_bin(model: GeneralsUNetV2, out_path: str) -> int:
    """Fold BatchNorm into Conv weights and export compact GNET v2 FP16 binary (< 5 MiB)."""
    was_training = model.training
    model.eval()
    d = os.path.dirname(out_path)
    if d:
        os.makedirs(d, exist_ok=True)

    conv_pairs = [
        ("stem", model.stem_conv, model.stem_bn),
        ("enc1_1_c1", model.enc1_1.conv1, model.enc1_1.bn1),
        ("enc1_1_c2", model.enc1_1.conv2, model.enc1_1.bn2),
        ("enc1_2_c1", model.enc1_2.conv1, model.enc1_2.bn1),
        ("enc1_2_c2", model.enc1_2.conv2, model.enc1_2.bn2),
        ("down1", model.down1_conv, model.down1_bn),
        ("enc2_1_c1", model.enc2_1.conv1, model.enc2_1.bn1),
        ("enc2_1_c2", model.enc2_1.conv2, model.enc2_1.bn2),
        ("enc2_2_c1", model.enc2_2.conv1, model.enc2_2.bn1),
        ("enc2_2_c2", model.enc2_2.conv2, model.enc2_2.bn2),
        ("down2", model.down2_conv, model.down2_bn),
        ("bot_1_c1", model.bot_1.conv1, model.bot_1.bn1),
        ("bot_1_c2", model.bot_1.conv2, model.bot_1.bn2),
        ("bot_2_c1", model.bot_2.conv1, model.bot_2.bn1),
        ("bot_2_c2", model.bot_2.conv2, model.bot_2.bn2),
        ("up2", model.up2_conv, model.up2_bn),
        ("dec2_1_c1", model.dec2_1.conv1, model.dec2_1.bn1),
        ("dec2_1_c2", model.dec2_1.conv2, model.dec2_1.bn2),
        ("dec2_2_c1", model.dec2_2.conv1, model.dec2_2.bn1),
        ("dec2_2_c2", model.dec2_2.conv2, model.dec2_2.bn2),
        ("up1", model.up1_conv, model.up1_bn),
        ("dec1_1_c1", model.dec1_1.conv1, model.dec1_1.bn1),
        ("dec1_1_c2", model.dec1_1.conv2, model.dec1_1.bn2),
        ("pol1", model.pol_conv1, model.pol_bn1),
    ]

    tf = model.bot_tf
    tf_tensors = [
        (tf.pos_emb, None),
        (tf.ln1.weight, tf.ln1.bias),
        (tf.qkv.weight, tf.qkv.bias),
        (tf.proj.weight, tf.proj.bias),
        (tf.ln2.weight, tf.ln2.bias),
        (tf.ffn1.weight, tf.ffn1.bias),
        (tf.ffn2.weight, tf.ffn2.bias),
    ]

    total_blocks = len(conv_pairs) + len(tf_tensors) + 2
    with open(out_path, "wb") as f:
        f.write(
            struct.pack(
                "<4sIIIIIIII",
                b"GNET",
                2,
                model.in_ch,
                model.c1,
                model.c2,
                model.c3,
                model.n_heads,
                model.ffn_dim,
                total_blocks,
            )
        )
        for _name, conv, bn in conv_pairs:
            w16, b32 = _fold_conv_bn(conv, bn)
            oc, ic, kh, kw = w16.shape
            f.write(struct.pack("<IIII", oc, ic, kh, kw))
            f.write(w16.tobytes(order="C"))
            f.write(b32.tobytes(order="C"))

        for w_t, b_t in tf_tensors:
            w_np = w_t.detach().float().cpu().numpy().astype("<f2")
            dims = list(w_np.shape)
            while len(dims) < 4:
                dims.append(1)
            f.write(struct.pack("<IIII", dims[0], dims[1], dims[2], dims[3]))
            f.write(w_np.tobytes(order="C"))
            if b_t is not None:
                f.write(_pack_tensor_fp32(b_t))

        wp = model.pol_out.weight.detach().float().cpu().numpy().astype("<f2")
        f.write(struct.pack("<IIII", wp.shape[0], wp.shape[1], wp.shape[2], wp.shape[3]))
        f.write(wp.tobytes(order="C"))
        f.write(_pack_tensor_fp32(model.pol_out.bias))

        wn = model.noop_fc.weight.detach().float().cpu().numpy().astype("<f2")
        f.write(struct.pack("<IIII", wn.shape[0], wn.shape[1], 1, 1))
        f.write(wn.tobytes(order="C"))
        f.write(_pack_tensor_fp32(model.noop_fc.bias))

    if was_training:
        model.train()
    size_bytes = os.path.getsize(out_path)
    if size_bytes >= 5 * 1024 * 1024:
        raise RuntimeError(f"Exported model exceeds 5 MiB: {size_bytes} bytes")
    return size_bytes
