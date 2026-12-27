"""Headless Blender 5.3 decimation, UV-seam-safe export & QA render for Poly Haven CC0 trees.

Input:  <cache>/raw_predecimate.npz
Output:
  <cache>/cc0_trees_meta.json
  <cache>/cc0_trees_verts.bin   (40-byte CampusVertex stream)
  <cache>/cc0_trees_indices.bin (uint32 index stream)
  <qa>                          (side-by-side 3-tree Cycles render check)
"""
import argparse
import json
import math
import sys
import time
from pathlib import Path

import numpy as np
import bpy
from mathutils import Vector

t0 = time.time()


def log(*args):
    print(f"[decimateCc0Trees {time.time() - t0:5.1f}s]", *args, flush=True)


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--cache", required=True)
    p.add_argument("--surfaces", required=True)
    p.add_argument("--qa", required=True)
    return p.parse_args(argv)


CAMPUS_VERT_DTYPE = np.dtype([
    ("px", "<f4"), ("py", "<f4"), ("pz", "<f4"),
    ("nx", "<f4"), ("ny", "<f4"), ("nz", "<f4"),
    ("u", "<f4"), ("v", "<f4"),
    ("col", "<u4"), ("extra", "<u4"),
])


def build_blender_obj(name: str, pos: np.ndarray, uv: np.ndarray, idx: np.ndarray):
    mesh = bpy.data.meshes.new(name)
    mesh.vertices.add(len(pos))
    mesh.vertices.foreach_set("co", pos.ravel())

    nf = len(idx)
    mesh.loops.add(nf * 3)
    mesh.loops.foreach_set("vertex_index", idx.ravel())

    mesh.polygons.add(nf)
    mesh.polygons.foreach_set("loop_start", np.arange(0, nf * 3, 3, dtype=np.int32))
    mesh.polygons.foreach_set("loop_total", np.full(nf, 3, dtype=np.int32))
    mesh.polygons.foreach_set("use_smooth", np.ones(nf, dtype=bool))
    mesh.update()

    uv_layer = mesh.uv_layers.new(name="UVMap")
    loop_verts = idx.ravel()
    uv_layer.data.foreach_set("uv", uv[loop_verts].ravel())

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def decimate_obj(obj, target_tris: int):
    cur_tris = len(obj.data.polygons)
    if cur_tris <= target_tris:
        log(f"  {obj.name}: {cur_tris} tris <= {target_tris}, keeping intact")
        return
    ratio = max(0.02, float(target_tris) / float(cur_tris))
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    mod = obj.modifiers.new("Decimate", type="DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = ratio
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.data.update()
    log(f"  {obj.name}: {cur_tris} -> {len(obj.data.polygons)} tris (ratio={ratio:.3f})")


def extract_loop_soup(obj):
    """Extract triangulated soup with per-loop smooth normals & UVs, deduplicating identical
    (pos, normal, uv) tuples cleanly without breaking UV seams."""
    mesh = obj.data
    mesh.calc_loop_triangles()
    uv_data = mesh.uv_layers[0].data

    n_tris = len(mesh.loop_triangles)
    n_verts = len(mesh.vertices)
    n_loops = len(mesh.loops)

    co_all = np.empty(n_verts * 3, dtype=np.float32)
    mesh.vertices.foreach_get("co", co_all)
    co_all = co_all.reshape(n_verts, 3)

    nrm_all = np.empty(n_verts * 3, dtype=np.float32)
    mesh.vertices.foreach_get("normal", nrm_all)
    nrm_all = nrm_all.reshape(n_verts, 3)

    loop_uv = np.empty(n_loops * 2, dtype=np.float32)
    uv_data.foreach_get("uv", loop_uv)
    loop_uv = loop_uv.reshape(n_loops, 2)

    tri_loops = np.empty(n_tris * 3, dtype=np.int32)
    tri_verts = np.empty(n_tris * 3, dtype=np.int32)
    mesh.loop_triangles.foreach_get("loops", tri_loops)
    mesh.loop_triangles.foreach_get("vertices", tri_verts)

    pos = co_all[tri_verts]
    nrm = nrm_all[tri_verts]
    uv = loop_uv[tri_loops]

    # Deduplicate exact (vert_id, quantized uv) pairs to shrink vertex buffer cleanly
    uv_q = np.round(uv * 8192.0).astype(np.int64)
    keys = (tri_verts.astype(np.int64) << 40) ^ ((uv_q[:, 0] & 0xFFFFF) << 20) ^ (uv_q[:, 1] & 0xFFFFF)
    _, first_idx, inv_idx = np.unique(keys, return_index=True, return_inverse=True)

    u_pos = pos[first_idx]
    u_nrm = nrm[first_idx]
    u_uv = uv[first_idx]
    # Normalize safety
    nlen = np.linalg.norm(u_nrm, axis=1, keepdims=True)
    u_nrm = np.where(nlen > 1e-6, u_nrm / np.maximum(nlen, 1e-6), np.array([0.0, 1.0, 0.0], dtype=np.float32))
    idx_out = inv_idx.astype(np.uint32)
    return u_pos, u_nrm, u_uv, idx_out


def pack_campus_verts(pos: np.ndarray, nrm: np.ndarray, uv: np.ndarray, ao: np.ndarray) -> np.ndarray:
    """Pack linear RGBA8 vertex AO into 40-byte CampusVertex records."""
    c_u8 = np.clip(np.round(ao * 255.0), 0, 255).astype(np.uint32)
    col_packed = c_u8 | (c_u8 << 8) | (c_u8 << 16) | (np.uint32(255) << 24)
    out = np.empty(len(pos), dtype=CAMPUS_VERT_DTYPE)
    out["px"] = pos[:, 0]
    out["py"] = pos[:, 1]
    out["pz"] = pos[:, 2]
    out["nx"] = nrm[:, 0]
    out["ny"] = nrm[:, 1]
    out["nz"] = nrm[:, 2]
    out["u"] = uv[:, 0]
    out["v"] = uv[:, 1]
    out["col"] = col_packed
    out["extra"] = 0
    return out


def compute_tree_ao(pos: np.ndarray, is_crown: bool, crown_center: np.ndarray, crown_r: float) -> np.ndarray:
    if is_crown:
        dist = np.linalg.norm(pos - crown_center[None, :], axis=1)
        rel = np.clip(dist / max(crown_r, 0.25), 0.0, 1.0)
        y_rel = np.clip((pos[:, 1] - (crown_center[1] - crown_r * 0.6)) / max(crown_r * 1.2, 0.25), 0.0, 1.0)
        return np.clip(0.68 + 0.22 * rel + 0.14 * y_rel, 0.66, 1.0).astype(np.float32)
    else:
        y_rel = np.clip(pos[:, 1] / 0.45, 0.0, 1.0)
        return np.clip(0.78 + 0.22 * y_rel, 0.78, 1.0).astype(np.float32)


def make_preview_mat(name: str, diff_path: Path, nr_path: Path, repeat: bool = True):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.78
    tex = nt.nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.load(str(diff_path))
    img.colorspace_settings.name = "sRGB"
    tex.image = img
    tex.extension = "REPEAT" if repeat else "EXTEND"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def split_blossom_clusters(pos: np.ndarray, nrm: np.ndarray, uv: np.ndarray, idx: np.ndarray,
                           crown_center: np.ndarray, crown_r: float, seed: int = 1):
    """Split a leaf mesh into lush inner emerald leaves (~54%) and outer clustered pink blossoms (~46%)."""
    tris = idx.reshape(-1, 3)
    tc = (pos[tris[:, 0]] + pos[tris[:, 1]] + pos[tris[:, 2]]) / 3.0
    rel_out = np.linalg.norm(tc - crown_center[None, :], axis=1) / max(crown_r, 0.25)
    # Coherent 3D cluster wave so blossoms form realistic flowering sprays instead of salt-and-pepper noise
    wave = (
        np.sin(tc[:, 0] * 4.8 + seed) * np.cos(tc[:, 2] * 4.5 - seed * 0.7)
        + 0.65 * np.sin(tc[:, 1] * 5.2 + tc[:, 0] * 3.1)
    )
    score = rel_out * 0.72 + wave * 0.34
    is_blossom = score > float(np.percentile(score, 54))

    def subset(mask):
        sub = tris[mask]
        used, inv = np.unique(sub.ravel(), return_inverse=True)
        return pos[used], nrm[used], uv[used], inv.astype(np.uint32)

    return subset(~is_blossom), subset(is_blossom)


def main():
    args = parse_args()
    cache = Path(args.cache)
    surfaces = Path(args.surfaces)
    data = np.load(cache / "raw_predecimate.npz")

    bpy.ops.wm.read_factory_settings(use_empty=True)

    # Material palette matching exportCpp.cjs injection
    textures = [
        {"name": "phTree01Trunk",    "file": "webSurfaces/phTree01Trunk.webp",    "isLinear": False, "repeat": True},
        {"name": "phTree01TrunkNR",  "file": "webSurfaces/phTree01TrunkNR.webp",  "isLinear": True,  "repeat": True},
        {"name": "phTree02Trunk",    "file": "webSurfaces/phTree02Trunk.webp",    "isLinear": False, "repeat": True},
        {"name": "phTree02TrunkNR",  "file": "webSurfaces/phTree02TrunkNR.webp",  "isLinear": True,  "repeat": True},
        {"name": "phIslandBranch",   "file": "webSurfaces/phIslandBranch.webp",   "isLinear": False, "repeat": True},
        {"name": "phIslandBranchNR", "file": "webSurfaces/phIslandBranchNR.webp", "isLinear": True,  "repeat": True},
        {"name": "phIslandLeaf",     "file": "webSurfaces/phIslandLeaf.webp",     "isLinear": False, "repeat": True},
        {"name": "phIslandLeafNR",   "file": "webSurfaces/phIslandLeafNR.webp",   "isLinear": True,  "repeat": True},
        {"name": "phIslandBlossom",  "file": "webSurfaces/phIslandBlossom.webp",  "isLinear": False, "repeat": True},
        {"name": "phTree03Trunk",    "file": "webSurfaces/phTree03Trunk.webp",    "isLinear": False, "repeat": True},
        {"name": "phTree03TrunkNR",  "file": "webSurfaces/phTree03TrunkNR.webp",  "isLinear": True,  "repeat": True},
        {"name": "phTree03Branch",   "file": "webSurfaces/phTree03Branch.webp",   "isLinear": False, "repeat": True},
        {"name": "phTree03BranchNR", "file": "webSurfaces/phTree03BranchNR.webp", "isLinear": True,  "repeat": True},
        {"name": "phTree03Leaf",     "file": "webSurfaces/phTree03Leaf.webp",     "isLinear": False, "repeat": True},
        {"name": "phTree03LeafNR",   "file": "webSurfaces/phTree03LeafNR.webp",   "isLinear": True,  "repeat": True},
        {"name": "phTree03Blossom",  "file": "webSurfaces/phTree03Blossom.webp",  "isLinear": False, "repeat": True},
    ]
    materials = [
        {"name": "phTree01Trunk",   "diff": "phTree01Trunk",  "nr": "phTree01TrunkNR",  "roughness": 0.92, "normalGain": 1.15, "kind": "bark"},
        {"name": "phTree02Trunk",   "diff": "phTree02Trunk",  "nr": "phTree02TrunkNR",  "roughness": 0.92, "normalGain": 1.15, "kind": "bark"},
        {"name": "phIslandBranch",  "diff": "phIslandBranch", "nr": "phIslandBranchNR", "roughness": 0.90, "normalGain": 1.10, "kind": "bark"},
        {"name": "phIslandLeaf",    "diff": "phIslandLeaf",   "nr": "phIslandLeafNR",   "roughness": 0.56, "normalGain": 0.95, "kind": "foliage"},
        {"name": "phIslandBlossom", "diff": "phIslandBlossom","nr": "phIslandLeafNR",   "roughness": 0.58, "normalGain": 0.85, "kind": "foliage"},
        {"name": "phTree03Trunk",   "diff": "phTree03Trunk",  "nr": "phTree03TrunkNR",  "roughness": 0.92, "normalGain": 1.15, "kind": "bark"},
        {"name": "phTree03Branch",  "diff": "phTree03Branch", "nr": "phTree03BranchNR", "roughness": 0.90, "normalGain": 1.10, "kind": "bark"},
        {"name": "phTree03Leaf",    "diff": "phTree03Leaf",   "nr": "phTree03LeafNR",   "roughness": 0.56, "normalGain": 0.95, "kind": "foliage"},
        {"name": "phTree03Blossom", "diff": "phTree03Blossom","nr": "phTree03LeafNR",   "roughness": 0.58, "normalGain": 0.85, "kind": "foliage"},
    ]

    all_verts = []
    all_indices = []
    baked_meshes = []
    v_cursor = 0
    i_cursor = 0

    def append_mesh(name: str, mat_name: str, pos, nrm, uv, idx, ao):
        nonlocal v_cursor, i_cursor
        verts = pack_campus_verts(pos, nrm, uv, ao)
        all_verts.append(verts)
        all_indices.append(idx.astype(np.uint32))
        bmin = pos.min(axis=0).tolist()
        bmax = pos.max(axis=0).tolist()
        mid = len(baked_meshes)
        baked_meshes.append({
            "name": name,
            "matName": mat_name,
            "vertexOffset": int(v_cursor),
            "vertexCount": int(len(verts)),
            "indexOffset": int(i_cursor),
            "indexCount": int(len(idx)),
            "aabbMin": [round(x, 5) for x in bmin],
            "aabbMax": [round(x, 5) for x in bmax],
        })
        v_cursor += len(verts)
        i_cursor += len(idx)
        return mid

    specs = [
        ("island_tree_01", "phTree01Trunk", "phIslandBranch", "phIslandLeaf", None),
        ("island_tree_02", "phTree02Trunk", "phIslandBranch", "phIslandLeaf", "phIslandBlossom"),
        ("tree_small_02",  "phTree03Trunk", "phTree03Branch", "phTree03Leaf", "phTree03Blossom"),
    ]

    preview_groups = []
    archetype_meshes = {}

    for si, (tid, m_trunk, m_branch, m_leaf, m_blossom) in enumerate(specs):
        log(f"Decimating {tid}...")
        o_t = build_blender_obj(f"{tid}_trunk",  data[f"{tid}_trunk_pos"],    data[f"{tid}_trunk_uv"],    data[f"{tid}_trunk_idx"])
        o_b = build_blender_obj(f"{tid}_branch", data[f"{tid}_branches_pos"], data[f"{tid}_branches_uv"], data[f"{tid}_branches_idx"])
        o_l = build_blender_obj(f"{tid}_leaves", data[f"{tid}_leaves_pos"],   data[f"{tid}_leaves_uv"],   data[f"{tid}_leaves_idx"])

        decimate_obj(o_t, 8000)
        decimate_obj(o_b, 12000)
        decimate_obj(o_l, 26000)

        tp, tn, tu, ti_ = extract_loop_soup(o_t)
        bp, bn, bu, bi_ = extract_loop_soup(o_b)
        lp, ln, lu, li_ = extract_loop_soup(o_l)

        crown_center = lp.mean(axis=0).astype(np.float32)
        crown_r = float(np.percentile(np.linalg.norm(lp - crown_center[None, :], axis=1), 95))

        id_t = append_mesh(f"{tid} · trunk",    m_trunk,  tp, tn, tu, ti_, compute_tree_ao(tp, False, crown_center, crown_r))
        id_b = append_mesh(f"{tid} · branches", m_branch, bp, bn, bu, bi_, compute_tree_ao(bp, False, crown_center, crown_r))
        id_l = append_mesh(f"{tid} · leaves",   m_leaf,   lp, ln, lu, li_, compute_tree_ao(lp, True,  crown_center, crown_r))

        archetype_meshes[si] = [id_t, id_b, id_l]

        if m_blossom is not None:
            (gp, gn, gu, gi_), (pp, pn, pu, pi_) = split_blossom_clusters(lp, ln, lu, li_, crown_center, crown_r, seed=si * 17 + 3)
            id_g = append_mesh(f"{tid}_pink · leaves",   m_leaf,    gp, gn, gu, gi_, compute_tree_ao(gp, True, crown_center, crown_r))
            id_p = append_mesh(f"{tid}_pink · blossoms", m_blossom, pp, pn, pu, pi_, compute_tree_ao(pp, True, crown_center, crown_r))
            # Archetype 3 = island_tree_02_pink, Archetype 4 = tree_small_02_pink
            archetype_meshes[2 + si] = [id_t, id_b, id_g, id_p]

        # Assign preview materials & spread side-by-side (Blender Z-up from Y-up)
        x_off = (si - 1) * 2.55
        o_t.data.materials.append(make_preview_mat(m_trunk, surfaces / f"{m_trunk}.webp", surfaces / f"{m_trunk}NR.webp", True))
        o_b.data.materials.append(make_preview_mat(m_branch, surfaces / f"{m_branch}.webp", surfaces / f"{m_branch}NR.webp", True))
        o_l.data.materials.append(make_preview_mat(m_leaf, surfaces / f"{m_leaf}.webp", surfaces / f"{m_leaf}NR.webp", True))
        for obj in (o_t, o_b, o_l):
            obj.rotation_euler = (math.pi * 0.5, 0.0, 0.0)
            obj.location = (x_off, 0.0, 0.0)
            preview_groups.append(obj)

    verts_blob = np.concatenate(all_verts).tobytes()
    indices_blob = np.concatenate(all_indices).tobytes()
    (cache / "cc0_trees_verts.bin").write_bytes(verts_blob)
    (cache / "cc0_trees_indices.bin").write_bytes(indices_blob)

    meta = {
        "textures": textures,
        "materials": materials,
        "bakedMeshes": baked_meshes,
        "archetypes": [archetype_meshes[i] for i in range(5)],
        "totalVerts": int(v_cursor),
        "totalIndices": int(i_cursor),
    }
    (cache / "cc0_trees_meta.json").write_text(json.dumps(meta, indent=2), "utf-8")
    log(f"Exported CC0 cache: {v_cursor} verts ({len(verts_blob)/(1024*1024):.2f} MB), "
        f"{i_cursor} indices ({len(indices_blob)/(1024*1024):.2f} MB), {len(baked_meshes)} meshes, 5 archetypes")

    # Render side-by-side QA check image (Blender Cycles CPU/GPU)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "OPTIX"
        prefs.get_devices()
        for d in prefs.devices:
            if d.type == "OPTIX":
                d.use = True
                scene.cycles.device = "GPU"
            else:
                d.use = False
    except Exception:
        pass
    scene.cycles.samples = 24
    scene.cycles.use_denoising = False
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 640
    scene.view_settings.view_transform = "Standard"

    # Ground plane
    bpy.ops.mesh.primitive_plane_add(size=18.0, location=(0.0, 0.0, 0.0))
    ground = bpy.context.active_object
    gm = bpy.data.materials.new("QaGround")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.38, 0.42, 0.36, 1.0)
    ground.data.materials.append(gm)

    # Sun + soft sky world
    world = bpy.data.worlds.new("QaWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.62, 0.74, 0.88, 1.0)
    bg.inputs["Strength"].default_value = 0.85
    scene.world = world

    sun_data = bpy.data.lights.new("QaSun", type="SUN")
    sun_data.energy = 3.2
    sun_obj = bpy.data.objects.new("QaSun", sun_data)
    sun_obj.rotation_euler = (math.radians(48), math.radians(15), math.radians(-35))
    scene.collection.objects.link(sun_obj)

    cam_data = bpy.data.cameras.new("QaCam")
    cam_data.lens = 38.0
    cam_obj = bpy.data.objects.new("QaCam", cam_data)
    cam_obj.location = (0.0, -7.2, 1.15)
    direction = Vector((0.0, 0.0, 0.85)) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    Path(args.qa).parent.mkdir(parents=True, exist_ok=True)
    scene.render.filepath = args.qa
    log(f"Rendering QA preview -> {args.qa}")
    bpy.ops.render.render(write_still=True)
    log("Done!")


if __name__ == "__main__":
    main()
