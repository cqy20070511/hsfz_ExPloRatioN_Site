"""Download Poly Haven CC0 photogrammetric 3D trees & bark scans into .cache/polyhaven/,
compile WebP PBR textures into work/v8/webSurfaces/, clean ground skirts, apply
KHR_texture_transform + OpenGL V-flip, decimate 3D leaf islands with vectorized
NumPy connected components, and invoke Blender 5.3 headless decimation.

Usage:
  python3 tools/prepareCc0Trees.py [--qa <path/to/cc0_trees_blender_qa.png>] [--skip-blender]
"""
import argparse
import colorsys
import json
import math
import subprocess
import sys
import urllib.request
from pathlib import Path

import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
CACHE_DIR = REPO_ROOT / ".cache" / "polyhaven"
OUT_CACHE = REPO_ROOT / ".cache" / "cc0_trees"
SURFACES_DIR = REPO_ROOT / "work" / "v8" / "webSurfaces"
UA = "ShipaiCampusAssetTool/1.0"

TREE_MODELS = ["island_tree_01", "island_tree_02", "tree_small_02"]
BARK_TEXTURES = ["japanese_camphor_bark", "palm_tree_bark"]


def log(*args):
    print("[prepareCc0Trees]", *args, flush=True)


def fetch_json(url: str):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read().decode("utf-8"))


def download_file(url: str, dst: Path):
    if dst.exists() and dst.stat().st_size > 0:
        return
    dst.parent.mkdir(parents=True, exist_ok=True)
    log(f"Downloading {url} -> {dst.relative_to(REPO_ROOT)}")
    tmp = dst.with_suffix(dst.suffix + ".part")
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=180) as resp, open(tmp, "wb") as f:
        while True:
            chunk = resp.read(1024 * 1024)
            if not chunk:
                break
            f.write(chunk)
    tmp.replace(dst)


def ensure_downloads():
    for tid in BARK_TEXTURES:
        tdir = CACHE_DIR / tid
        for part in ("diff", "nor_gl", "arm"):
            url = f"https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/{tid}/{tid}_{part}_1k.jpg"
            download_file(url, tdir / f"{tid}_{part}_1k.jpg")

    for mid in TREE_MODELS:
        mdir = CACHE_DIR / mid
        gltf_dst = mdir / f"{mid}_1k.gltf"
        meta = fetch_json(f"https://api.polyhaven.com/files/{mid}")
        gltf_info = meta["gltf"]["1k"]["gltf"]
        download_file(gltf_info["url"], gltf_dst)
        for rel_path, inc_info in sorted(gltf_info.get("include", {}).items()):
            download_file(inc_info["url"], mdir / rel_path)


def load_rgb(path: Path, size: int) -> np.ndarray:
    im = Image.open(path).convert("RGB")
    if im.size != (size, size):
        im = im.resize((size, size), Image.LANCZOS)
    return np.array(im, dtype=np.float32)


def compile_tileable_bark(src_dir: Path, src_id: str, out_name: str, target_mean: float, size: int = 1024):
    """Mean-neutralized tileable bark scan (multiplied by vertex colors in-engine)."""
    d = load_rgb(src_dir / f"{src_id}_diff_1k.jpg", size)
    n = load_rgb(src_dir / f"{src_id}_nor_gl_1k.jpg", size)
    arm = load_rgb(src_dir / f"{src_id}_arm_1k.jpg", size)

    lum = 0.24 * d[:, :, 0] + 0.66 * d[:, :, 1] + 0.10 * d[:, :, 2]
    mean_rgb = d.mean(axis=(0, 1))
    mean_lum = float(lum.mean())
    mean_ao = float(arm[:, :, 0].mean())

    # Preserve natural color micro-variation and crevice AO while normalizing brightness
    scale = target_mean / max(mean_lum, 1.0)
    out_d = np.empty_like(d)
    for c in range(3):
        rel = d[:, :, c] - mean_rgb[c]
        out_d[:, :, c] = target_mean + rel * scale * 0.92 + (arm[:, :, 0] - mean_ao) * 0.32
    out_d = np.clip(np.round(out_d), 0, 255).astype(np.uint8)

    out_nr = np.empty_like(n)
    out_nr[:, :, 0] = 127.5 + (n[:, :, 0] - 127.5) * 1.35
    out_nr[:, :, 1] = 127.5 + (n[:, :, 1] - 127.5) * 1.35
    out_nr[:, :, 2] = np.clip(arm[:, :, 1], 110.0, 250.0)
    out_nr = np.clip(np.round(out_nr), 0, 255).astype(np.uint8)

    Image.fromarray(out_d, "RGB").save(SURFACES_DIR / f"{out_name}.webp", "WEBP", quality=90, method=6)
    Image.fromarray(out_nr, "RGB").save(SURFACES_DIR / f"{out_name}NR.webp", "WEBP", quality=92, method=6)
    log(f"Compiled {out_name}.webp (mean={out_d.mean(axis=(0,1)).round(1)}, "
        f"{(SURFACES_DIR / (out_name + '.webp')).stat().st_size // 1024} KB / "
        f"{(SURFACES_DIR / (out_name + 'NR.webp')).stat().st_size // 1024} KB)")


def compile_model_pbr(diff_path: Path, nor_path: Path, arm_path: Path, out_name: str,
                      size: int, ao_weight: float = 0.30, rough_min: float = 70.0, rough_max: float = 248.0,
                      nor_gain: float = 1.15, quality_d: int = 88, quality_nr: int = 90):
    """Keep authentic photogrammetric colors intact; inject subtle ARM crevice AO into diff."""
    d = load_rgb(diff_path, size)
    n = load_rgb(nor_path, size)
    arm = load_rgb(arm_path, size)

    ao = np.clip(arm[:, :, 0] / 255.0, 0.0, 1.0)
    out_d = np.clip(np.round(d * ((1.0 - ao_weight) + ao_weight * ao[:, :, None])), 0, 255).astype(np.uint8)

    out_nr = np.empty_like(n)
    out_nr[:, :, 0] = 127.5 + (n[:, :, 0] - 127.5) * nor_gain
    out_nr[:, :, 1] = 127.5 + (n[:, :, 1] - 127.5) * nor_gain
    out_nr[:, :, 2] = np.clip(arm[:, :, 1], rough_min, rough_max)
    out_nr = np.clip(np.round(out_nr), 0, 255).astype(np.uint8)

    Image.fromarray(out_d, "RGB").save(SURFACES_DIR / f"{out_name}.webp", "WEBP", quality=quality_d, method=6)
    Image.fromarray(out_nr, "RGB").save(SURFACES_DIR / f"{out_name}NR.webp", "WEBP", quality=quality_nr, method=6)
    log(f"Compiled {out_name}.webp ({size}x{size}, "
        f"{(SURFACES_DIR / (out_name + '.webp')).stat().st_size // 1024} KB / "
        f"{(SURFACES_DIR / (out_name + 'NR.webp')).stat().st_size // 1024} KB)")


def compile_blossom_variant(leaf_diff_path: Path, arm_path: Path, out_name: str, size: int = 512):
    """Shift scanned leaf albedo into natural Guangzhou pink bauhinia petal colors (#e97d9a..#fae0e6)
    while preserving real scanned venation & cellular brightness detail."""
    d = load_rgb(leaf_diff_path, size) / 255.0
    arm = load_rgb(arm_path, size)
    ao = np.clip(arm[:, :, 0] / 255.0, 0.0, 1.0)
    lum = np.clip(0.299 * d[:, :, 0] + 0.587 * d[:, :, 1] + 0.114 * d[:, :, 2], 0.0, 1.0)
    # Stretch midtones cleanly so venation reads softly on petals
    p_lo, p_hi = np.percentile(lum, [5, 95])
    t = np.clip((lum - p_lo) / max(p_hi - p_lo, 0.05), 0.0, 1.0)

    c_deep = np.array([0.82, 0.36, 0.51], dtype=np.float32)  # rich bauhinia rose
    c_mid  = np.array([0.92, 0.56, 0.67], dtype=np.float32)  # soft pink
    c_tip  = np.array([0.98, 0.85, 0.88], dtype=np.float32)  # blush white edge
    rgb = np.where(
        t[:, :, None] < 0.55,
        c_deep + (c_mid - c_deep) * (t[:, :, None] / 0.55),
        c_mid + (c_tip - c_mid) * ((t[:, :, None] - 0.55) / 0.45),
    )
    rgb = rgb * (0.78 + 0.22 * ao[:, :, None])
    out = np.clip(np.round(rgb * 255.0), 0, 255).astype(np.uint8)
    Image.fromarray(out, "RGB").save(SURFACES_DIR / f"{out_name}.webp", "WEBP", quality=88, method=6)
    log(f"Compiled {out_name}.webp ({size}x{size}, {(SURFACES_DIR / (out_name + '.webp')).stat().st_size // 1024} KB)")


def compile_all_textures():
    SURFACES_DIR.mkdir(parents=True, exist_ok=True)
    # 1. Tileable bark scans for procedural kapok & palm trees
    compile_tileable_bark(CACHE_DIR / "japanese_camphor_bark", "japanese_camphor_bark", "bark", target_mean=182.0, size=1024)
    compile_tileable_bark(CACHE_DIR / "palm_tree_bark", "palm_tree_bark", "palmBark", target_mean=186.0, size=1024)

    # 2. Dedicated 3D scanned tree textures (keeping authentic real colors)
    d1 = CACHE_DIR / "island_tree_01" / "textures"
    compile_model_pbr(d1 / "island_tree_01_diff_1k.jpg", d1 / "island_tree_01_nor_gl_1k.jpg", d1 / "island_tree_01_arm_1k.jpg", "phTree01Trunk", 1024)
    compile_model_pbr(d1 / "island_tree_01_branches_diff_1k.jpg", d1 / "island_tree_01_branches_nor_gl_1k.jpg", d1 / "island_tree_01_branches_arm_1k.jpg", "phIslandBranch", 1024)
    compile_model_pbr(d1 / "island_tree_01_leaves_diff_1k.jpg", d1 / "island_tree_01_leaves_nor_gl_1k.jpg", d1 / "island_tree_01_leaves_arm_1k.jpg", "phIslandLeaf", 512, ao_weight=0.24, rough_min=95.0, rough_max=190.0)
    compile_blossom_variant(d1 / "island_tree_01_leaves_diff_1k.jpg", d1 / "island_tree_01_leaves_arm_1k.jpg", "phIslandBlossom", 512)

    d2 = CACHE_DIR / "island_tree_02" / "textures"
    compile_model_pbr(d2 / "island_tree_02_diff_1k.jpg", d2 / "island_tree_02_nor_gl_1k.jpg", d2 / "island_tree_02_arm_1k.jpg", "phTree02Trunk", 1024)

    d3 = CACHE_DIR / "tree_small_02" / "textures"
    compile_model_pbr(d3 / "tree_small_02_diff_1k.jpg", d3 / "tree_small_02_nor_gl_1k.jpg", d3 / "tree_small_02_arm_1k.jpg", "phTree03Trunk", 1024)
    compile_model_pbr(d3 / "tree_small_02_branch_diff_1k.jpg", d3 / "tree_small_02_branch_nor_gl_1k.jpg", d3 / "tree_small_02_branch_arm_1k.jpg", "phTree03Branch", 1024)
    compile_model_pbr(d3 / "tree_small_02_leaves_diff_1k.jpg", d3 / "tree_small_02_leaves_nor_gl_1k.jpg", d3 / "tree_small_02_leaves_arm_1k.jpg", "phTree03Leaf", 512, ao_weight=0.24, rough_min=95.0, rough_max=190.0)
    compile_blossom_variant(d3 / "tree_small_02_leaves_diff_1k.jpg", d3 / "tree_small_02_leaves_arm_1k.jpg", "phTree03Blossom", 512)


# ---------------------------------------------------------------------------
# glTF loader (with node transform, KHR_texture_transform & OpenGL V-flip)
# ---------------------------------------------------------------------------

COMPONENT_DTYPE = {
    5120: np.int8,
    5121: np.uint8,
    5122: np.int16,
    5123: np.uint16,
    5125: np.uint32,
    5126: np.float32,
}
TYPE_COMPONENTS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def read_accessor(gltf: dict, bin_bytes: bytes, acc_idx: int) -> np.ndarray:
    acc = gltf["accessors"][acc_idx]
    bv = gltf["bufferViews"][acc["bufferView"]]
    dtype = np.dtype(COMPONENT_DTYPE[acc["componentType"]])
    n_comp = TYPE_COMPONENTS[acc["type"]]
    count = acc["count"]
    offset = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = bv.get("byteStride", 0)
    elem_bytes = dtype.itemsize * n_comp
    if stride == 0 or stride == elem_bytes:
        arr = np.frombuffer(bin_bytes, dtype=dtype, count=count * n_comp, offset=offset).copy()
        return arr.reshape(count, n_comp) if n_comp > 1 else arr
    raw = np.frombuffer(bin_bytes, dtype=np.uint8, count=stride * count, offset=offset).reshape(count, stride)
    arr = np.frombuffer(raw[:, :elem_bytes].tobytes(), dtype=dtype).reshape(count, n_comp)
    return arr if n_comp > 1 else arr.ravel()


def quat_to_mat4(q):
    x, y, z, w = q
    m = np.eye(4, dtype=np.float64)
    m[0, 0] = 1 - 2 * (y * y + z * z)
    m[0, 1] = 2 * (x * y - z * w)
    m[0, 2] = 2 * (x * z + y * w)
    m[1, 0] = 2 * (x * y + z * w)
    m[1, 1] = 1 - 2 * (x * x + z * z)
    m[1, 2] = 2 * (y * z - x * w)
    m[2, 0] = 2 * (x * z - y * w)
    m[2, 1] = 2 * (y * z + x * w)
    m[2, 2] = 1 - 2 * (x * x + y * y)
    return m


def node_local_mat(node: dict) -> np.ndarray:
    if "matrix" in node:
        return np.array(node["matrix"], dtype=np.float64).reshape(4, 4).T
    t = node.get("translation", [0.0, 0.0, 0.0])
    r = node.get("rotation", [0.0, 0.0, 0.0, 1.0])
    s = node.get("scale", [1.0, 1.0, 1.0])
    mt = np.eye(4, dtype=np.float64)
    mt[:3, 3] = t
    mr = quat_to_mat4(r)
    ms = np.diag([s[0], s[1], s[2], 1.0])
    return mt @ mr @ ms


def load_gltf_parts(model_id: str):
    mdir = CACHE_DIR / model_id
    gltf = json.loads((mdir / f"{model_id}_1k.gltf").read_text("utf-8"))
    bin_uri = gltf["buffers"][0]["uri"]
    bin_bytes = (mdir / bin_uri).read_bytes()

    # Accumulate node transforms (handles single-node or hierarchical scene)
    nodes = gltf.get("nodes", [])
    mesh_mat = {}
    def walk(ni, parent_m):
        node = nodes[ni]
        wm = parent_m @ node_local_mat(node)
        if "mesh" in node:
            mesh_mat[node["mesh"]] = wm
        for ch in node.get("children", []):
            walk(ch, wm)
    scene_idx = gltf.get("scene", 0)
    for root in gltf["scenes"][scene_idx]["nodes"]:
        walk(root, np.eye(4, dtype=np.float64))

    mats = gltf.get("materials", [])
    parts = {}
    for mi, mesh in enumerate(gltf["meshes"]):
        wm = mesh_mat.get(mi, np.eye(4, dtype=np.float64))
        for prim in mesh["primitives"]:
            mat = mats[prim["material"]]
            mname = mat["name"].lower()
            if "leave" in mname:
                key = "leaves"
            elif "branch" in mname:
                key = "branches"
            else:
                key = "trunk"

            pos = read_accessor(gltf, bin_bytes, prim["attributes"]["POSITION"]).astype(np.float64)
            pos = (pos @ wm[:3, :3].T) + wm[:3, 3]
            pos = pos.astype(np.float32)

            pbr = mat.get("pbrMetallicRoughness", {})
            bct = pbr.get("baseColorTexture", {})
            tc_idx = bct.get("texCoord", 0)
            uv_key = f"TEXCOORD_{tc_idx}"
            if uv_key not in prim["attributes"]:
                uv_key = "TEXCOORD_0"
            uv = read_accessor(gltf, bin_bytes, prim["attributes"][uv_key]).astype(np.float32)

            # Bake KHR_texture_transform & convert glTF top-left V -> OpenGL bottom-left V (flipY=true)
            khr = bct.get("extensions", {}).get("KHR_texture_transform", {})
            off = khr.get("offset", [0.0, 0.0])
            scl = khr.get("scale", [1.0, 1.0])
            u_gl = uv[:, 0] * float(scl[0]) + float(off[0])
            v_gl = 1.0 - (uv[:, 1] * float(scl[1]) + float(off[1]))
            uv_out = np.stack([u_gl, v_gl], axis=-1).astype(np.float32)

            idx = read_accessor(gltf, bin_bytes, prim["indices"]).astype(np.uint32).reshape(-1, 3)
            log(f"  {model_id}.{key}: {len(pos)} verts, {len(idx)} tris, uvKey={uv_key}, "
                f"khr={khr if khr else 'none'}, uvMin={uv_out.min(axis=0).round(2)}, uvMax={uv_out.max(axis=0).round(2)}")
            parts[key] = (pos, uv_out, idx)
    return parts


def compact_mesh(pos: np.ndarray, uv: np.ndarray, faces: np.ndarray):
    used, inv = np.unique(faces.ravel(), return_inverse=True)
    return pos[used], uv[used], inv.astype(np.uint32).reshape(-1, 3)


def remove_ground_skirt(pos: np.ndarray, uv: np.ndarray, faces: np.ndarray):
    """Strip flat sandy ground skirts around scanned island_tree trunks and gently anchor roots."""
    y_min = float(pos[:, 1].min())
    y_max = float(pos[:, 1].max())
    total_h = max(y_max - y_min, 1e-4)

    # Measure core trunk center & radius slightly above the skirt plane (10%..22% height)
    core_mask = (pos[:, 1] > y_min + 0.12 * total_h) & (pos[:, 1] < y_min + 0.25 * total_h)
    if core_mask.sum() < 20:
        core_mask = pos[:, 1] > y_min + 0.08 * total_h
    cx0 = float(np.median(pos[core_mask, 0]))
    cz0 = float(np.median(pos[core_mask, 2]))
    r_core_pts = np.hypot(pos[core_mask, 0] - cx0, pos[core_mask, 2] - cz0)
    r_core = float(np.percentile(r_core_pts, 85))
    r_core = max(r_core, 0.25)

    p0, p1, p2 = pos[faces[:, 0]], pos[faces[:, 1]], pos[faces[:, 2]]
    fn = np.cross(p1 - p0, p2 - p0)
    flen = np.linalg.norm(fn, axis=1) + 1e-9
    ny = fn[:, 1] / flen
    fc = (p0 + p1 + p2) / 3.0
    fr = np.hypot(fc[:, 0] - cx0, fc[:, 2] - cz0)

    low_band = fc[:, 1] < (y_min + 0.11 * total_h)
    is_skirt = low_band & (((ny > 0.65) & (fr > r_core * 1.18)) | (fr > r_core * 1.65))
    keep = ~is_skirt
    removed = int(is_skirt.sum())
    if removed > 0 and keep.sum() > 200:
        pos, uv, faces = compact_mesh(pos, uv, faces[keep])
        log(f"    Removed {removed} ground skirt tris (r_core={r_core:.2f}m, kept {len(faces)} tris)")
    else:
        log(f"    Ground skirt clean (removed={removed}, r_core={r_core:.2f}m)")
    return pos, uv, faces, cx0, cz0


def connected_components_from_faces(num_verts: int, faces: np.ndarray, rounds: int = 16) -> np.ndarray:
    """Fast vectorized NumPy pointer-jumping connected components on vertex indices."""
    parent = np.arange(num_verts, dtype=np.int32)
    a = faces[:, 0].astype(np.int32)
    b = faces[:, 1].astype(np.int32)
    c = faces[:, 2].astype(np.int32)
    for _ in range(rounds):
        pa, pb, pc = parent[a], parent[b], parent[c]
        mn = np.minimum(np.minimum(pa, pb), pc)
        np.minimum.at(parent, a, mn)
        np.minimum.at(parent, b, mn)
        np.minimum.at(parent, c, mn)
        np.minimum.at(parent, pa, mn)
        np.minimum.at(parent, pb, mn)
        np.minimum.at(parent, pc, mn)
        # Double pointer jump path compression
        nxt = parent[parent]
        changed = bool(np.any(nxt != parent))
        parent = nxt
        if not changed:
            break
    # Final full flatten
    for _ in range(4):
        parent = parent[parent]
    return parent


def thin_leaf_islands(pos: np.ndarray, uv: np.ndarray, faces: np.ndarray, target_leaves: int = 9000):
    """Keep target_leaves spatially stratified 3D leaf islands and scale each leaf
    around its petiole anchor so canopy volume stays lush with zero billboard cards."""
    comp = connected_components_from_faces(len(pos), faces, rounds=14)
    face_comp = comp[faces[:, 0]]
    uniq_ids, inv_comp = np.unique(face_comp, return_inverse=True)
    n_total = len(uniq_ids)
    log(f"    Leaves: found {n_total} 3D leaf islands from {len(faces)} tris")

    if n_total <= target_leaves:
        return pos, uv, faces

    # Compute per-island centroid via bincount for spatial stratification
    v_used, v_inv = np.unique(faces.ravel(), return_inverse=True)
    v_comp_id = comp[v_used]
    # Map component IDs to 0..n_total-1
    v_local = np.searchsorted(uniq_ids, v_comp_id)
    v_cnt = np.bincount(v_local, minlength=n_total).astype(np.float64)
    v_cnt_safe = np.maximum(v_cnt, 1.0)
    vp = pos[v_used].astype(np.float64)
    cx = np.bincount(v_local, weights=vp[:, 0], minlength=n_total) / v_cnt_safe
    cy = np.bincount(v_local, weights=vp[:, 1], minlength=n_total) / v_cnt_safe
    cz = np.bincount(v_local, weights=vp[:, 2], minlength=n_total) / v_cnt_safe

    # Sort spatially by coarse quantized (y, x, z) and pick uniform stride
    qx = np.floor((cx - cx.min()) / max(float(np.ptp(cx)), 1e-4) * 16.0).astype(np.int32)
    qy = np.floor((cy - cy.min()) / max(float(np.ptp(cy)), 1e-4) * 16.0).astype(np.int32)
    qz = np.floor((cz - cz.min()) / max(float(np.ptp(cz)), 1e-4) * 16.0).astype(np.int32)
    order = np.lexsort((qz, qx, qy))
    pick_pos = np.linspace(0, n_total - 1, target_leaves, dtype=np.int64)
    kept_local = np.sort(order[pick_pos])
    keep_flag = np.zeros(n_total, dtype=bool)
    keep_flag[kept_local] = True

    kept_faces = faces[keep_flag[inv_comp]]
    pos_k, uv_k, faces_k = compact_mesh(pos, uv, kept_faces)

    # Scale each kept 3D leaf around its own centroid to preserve lush visual fullness
    comp_k = connected_components_from_faces(len(pos_k), faces_k, rounds=12)
    uniq_k, inv_k = np.unique(comp_k, return_inverse=True)
    n_k = len(uniq_k)
    cnt_k = np.maximum(np.bincount(inv_k, minlength=n_k).astype(np.float64), 1.0)
    mx = np.bincount(inv_k, weights=pos_k[:, 0], minlength=n_k) / cnt_k
    my = np.bincount(inv_k, weights=pos_k[:, 1], minlength=n_k) / cnt_k
    mz = np.bincount(inv_k, weights=pos_k[:, 2], minlength=n_k) / cnt_k
    centers = np.stack([mx, my, mz], axis=-1).astype(np.float32)

    scale = float(np.clip((n_total / float(target_leaves)) ** 0.32, 1.35, 1.95))
    vc = centers[inv_k]
    pos_k = vc + (pos_k - vc) * scale
    log(f"    Thinned leaves -> {n_k} 3D islands, {len(faces_k)} tris (scale={scale:.2f}x)")
    return pos_k, uv_k, faces_k


def filter_tiny_branches(pos: np.ndarray, uv: np.ndarray, faces: np.ndarray, max_tris: int = 120000):
    if len(faces) <= max_tris:
        return pos, uv, faces
    comp = connected_components_from_faces(len(pos), faces, rounds=12)
    face_comp = comp[faces[:, 0]]
    uniq_ids, inv_comp = np.unique(face_comp, return_inverse=True)
    n_c = len(uniq_ids)
    # Compute bounding box diagonal per connected branch piece
    v_used = np.unique(faces.ravel())
    vl = np.searchsorted(uniq_ids, comp[v_used])
    vp = pos[v_used]
    mnx = np.full(n_c, 1e9, dtype=np.float32); mxx = np.full(n_c, -1e9, dtype=np.float32)
    mny = np.full(n_c, 1e9, dtype=np.float32); mxy = np.full(n_c, -1e9, dtype=np.float32)
    mnz = np.full(n_c, 1e9, dtype=np.float32); mxz = np.full(n_c, -1e9, dtype=np.float32)
    np.minimum.at(mnx, vl, vp[:, 0]); np.maximum.at(mxx, vl, vp[:, 0])
    np.minimum.at(mny, vl, vp[:, 1]); np.maximum.at(mxy, vl, vp[:, 1])
    np.minimum.at(mnz, vl, vp[:, 2]); np.maximum.at(mxz, vl, vp[:, 2])
    diag = np.sqrt((mxx - mnx) ** 2 + (mxy - mny) ** 2 + (mxz - mnz) ** 2)
    thresh = 0.04
    keep_c = diag >= thresh
    # Keep at least 60% of triangles if threshold was too aggressive
    while keep_c[inv_comp].sum() < len(faces) * 0.55 and thresh > 0.005:
        thresh *= 0.65
        keep_c = diag >= thresh
    kept_faces = faces[keep_c[inv_comp]]
    pos_k, uv_k, faces_k = compact_mesh(pos, uv, kept_faces)
    log(f"    Filtered branches (diag>={thresh:.3f}m): {len(faces)} -> {len(faces_k)} tris ({int(keep_c.sum())}/{n_c} comps)")
    return pos_k, uv_k, faces_k


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--qa", default=str(REPO_ROOT / ".cache" / "cc0_trees" / "cc0_trees_blender_qa.png"))
    parser.add_argument("--skip-blender", action="store_true")
    parser.add_argument("--skip-download", action="store_true")
    args = parser.parse_args()

    OUT_CACHE.mkdir(parents=True, exist_ok=True)
    if not args.skip_download:
        ensure_downloads()
    compile_all_textures()

    raw_payload = {}
    for mid in TREE_MODELS:
        log(f"Processing glTF: {mid}")
        parts = load_gltf_parts(mid)
        t_pos, t_uv, t_idx = parts["trunk"]
        b_pos, b_uv, b_idx = parts["branches"]
        l_pos, l_uv, l_idx = parts["leaves"]

        t_pos, t_uv, t_idx, cx0, cz0 = remove_ground_skirt(t_pos, t_uv, t_idx)
        b_pos, b_uv, b_idx = filter_tiny_branches(b_pos, b_uv, b_idx, max_tris=120000)
        l_pos, l_uv, l_idx = thin_leaf_islands(l_pos, l_uv, l_idx, target_leaves=9000)

        # Normalize: trunk base center -> (0, 0, 0), leaf p95 XZ radius -> 1.0, total height -> 1.68
        y_min = float(t_pos[:, 1].min())
        y_max = float(max(t_pos[:, 1].max(), b_pos[:, 1].max(), l_pos[:, 1].max()))
        total_h = max(y_max - y_min, 1e-4)
        leaf_r = np.hypot(l_pos[:, 0] - cx0, l_pos[:, 2] - cz0)
        r_p95 = float(np.percentile(leaf_r, 95))
        r_scale = 1.0 / max(r_p95, 0.25)
        y_scale = 1.68 / total_h

        def norm_pts(p):
            out = np.empty_like(p)
            out[:, 0] = (p[:, 0] - cx0) * r_scale
            out[:, 1] = (p[:, 1] - y_min) * y_scale
            out[:, 2] = (p[:, 2] - cz0) * r_scale
            return out

        t_pos = norm_pts(t_pos)
        b_pos = norm_pts(b_pos)
        l_pos = norm_pts(l_pos)

        # Gently anchor lowest trunk vertices below ground (y = -0.035) so roots never float
        low_t = t_pos[:, 1] < 0.04
        if low_t.any():
            t_pos[low_t, 1] = np.minimum(t_pos[low_t, 1], -0.035) + (t_pos[low_t, 1] * 0.15)
        # Re-anchor minimum at -0.035
        t_pos[t_pos[:, 1] < -0.035, 1] = -0.035

        log(f"  Normalized {mid}: r_p95={r_p95:.2f}m h={total_h:.2f}m -> XZ_r=1.0, Y=[{t_pos[:,1].min():.3f}, {l_pos[:,1].max():.3f}]")

        raw_payload[f"{mid}_trunk_pos"] = t_pos
        raw_payload[f"{mid}_trunk_uv"] = t_uv
        raw_payload[f"{mid}_trunk_idx"] = t_idx
        raw_payload[f"{mid}_branches_pos"] = b_pos
        raw_payload[f"{mid}_branches_uv"] = b_uv
        raw_payload[f"{mid}_branches_idx"] = b_idx
        raw_payload[f"{mid}_leaves_pos"] = l_pos
        raw_payload[f"{mid}_leaves_uv"] = l_uv
        raw_payload[f"{mid}_leaves_idx"] = l_idx

    npz_path = OUT_CACHE / "raw_predecimate.npz"
    np.savez(npz_path, **raw_payload)
    log(f"Saved pre-decimated cache: {npz_path} ({npz_path.stat().st_size / (1024*1024):.1f} MB)")

    if not args.skip_blender:
        blender_script = REPO_ROOT / "tools" / "decimateCc0TreesBlender.py"
        cmd = [
            "flatpak", "run", "--filesystem=home", "org.blender.Blender",
            "--background", "--python", str(blender_script),
            "--", "--cache", str(OUT_CACHE),
            "--surfaces", str(SURFACES_DIR),
            "--qa", str(Path(args.qa).resolve()),
        ]
        log("Running Blender 5.3 decimation:", " ".join(cmd))
        res = subprocess.run(cmd)
        if res.returncode != 0:
            raise SystemExit(res.returncode)


if __name__ == "__main__":
    main()
