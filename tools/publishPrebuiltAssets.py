#!/usr/bin/env python3
"""Pack and publish versioned offline prebuilt assets to a GitHub Release.

Stores heavy/non-reproducible binary assets (Poly Haven CC0 trees, VoxelGI core,
AI model weights) as immutable versioned attachments on a dedicated prerelease
tag (default: `godot-assets`), keeping them completely out of Git history.

Usage:
  python3 tools/publishPrebuiltAssets.py [--pack all|cc0-trees|gi-and-ai] [--version vN] [--dry-run]
"""
import argparse
import hashlib
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
MANIFEST_PATH = REPO_ROOT / "tools" / "prebuilt_assets.json"

PACK_DEFS: dict[str, list[str]] = {
    "cc0-trees": [
        ".cache/cc0_trees/cc0_trees_meta.json",
        ".cache/cc0_trees/cc0_trees_verts.bin",
        ".cache/cc0_trees/cc0_trees_indices.bin",
    ],
    "gi-and-ai": [
        "godot/assets/gi/voxelgi_core.res",
        "godot/assets/models/douzero_wp_fp16.bin",
        "godot/assets/models/generals_ffa_fp16.bin",
    ],
}


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def load_manifest() -> dict:
    if MANIFEST_PATH.exists():
        return json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    return {}


def next_version(existing_entry: dict | None) -> str:
    if not existing_entry:
        return "v1"
    ver = str(existing_entry.get("version", ""))
    m = re.fullmatch(r"v(\d+)", ver)
    if not m:
        return "v1"
    return f"v{int(m.group(1)) + 1}"


def ensure_release(repo: str, tag: str, target: str) -> None:
    check = subprocess.run(
        ["gh", "release", "view", tag, "-R", repo],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    if check.returncode == 0:
        return
    print(f"[publishPrebuiltAssets] Creating prerelease '{tag}' on {repo} (target={target})...", flush=True)
    subprocess.run(
        [
            "gh",
            "release",
            "create",
            tag,
            "-R",
            repo,
            "--prerelease",
            "--target",
            target,
            "--title",
            "Godot Prebuilt Offline Assets",
            "--notes",
            "Versioned offline prebuilt assets (CC0 trees, VoxelGI, AI models) consumed by Godot Release CI. "
            "Stored as Release attachments (never committed to Git).",
        ],
        check=True,
    )


def pack_tar_zst(files: list[str], out_path: Path) -> None:
    for rel in files:
        full = REPO_ROOT / rel
        if not full.is_file():
            raise FileNotFoundError(f"Missing required prebuilt asset: {full}")

    tar_cmd = [
        "tar",
        "--sort=name",
        "--owner=0",
        "--group=0",
        "--numeric-owner",
        "-cf",
        "-",
        *files,
    ]
    zstd_cmd = ["zstd", "-19", "-T0", "-q", "-o", str(out_path)]
    tar_proc = subprocess.Popen(tar_cmd, cwd=str(REPO_ROOT), stdout=subprocess.PIPE)
    assert tar_proc.stdout is not None
    zstd_proc = subprocess.Popen(zstd_cmd, stdin=tar_proc.stdout)
    tar_proc.stdout.close()
    zstd_rc = zstd_proc.wait()
    tar_rc = tar_proc.wait()
    if tar_rc != 0:
        raise RuntimeError(f"tar failed with exit code {tar_rc}")
    if zstd_rc != 0:
        raise RuntimeError(f"zstd failed with exit code {zstd_rc}")


def main() -> None:
    parser = argparse.ArgumentParser(description="Publish versioned Godot prebuilt assets to GitHub Releases.")
    parser.add_argument("--repo", default="cqy20070511/hsfz_ExPloRatioN_Site", help="GitHub repo (owner/name)")
    parser.add_argument("--tag", default="godot-assets", help="Release tag storing prebuilt assets")
    parser.add_argument(
        "--target",
        default="a91689a10c6a311ed7f07daba654c8a6ef8ecb7a",
        help="Full commit SHA or branch target used only if creating the release for the first time",
    )
    parser.add_argument("--pack", choices=["all", *PACK_DEFS.keys()], default="all", help="Pack to publish")
    parser.add_argument("--version", default=None, help="Explicit version label (e.g. v2); auto-increments if omitted")
    parser.add_argument("--dry-run", action="store_true", help="Build archives and print hashes without uploading")
    args = parser.parse_args()

    manifest = load_manifest()
    packs_map: dict = dict(manifest.get("packs", {}))
    selected = list(PACK_DEFS.keys()) if args.pack == "all" else [args.pack]

    tmp_dir = Path(tempfile.mkdtemp(prefix="godot_prebuilt_"))
    try:
        built: list[tuple[str, str, Path, str, int, list[str]]] = []
        for pack_name in selected:
            files = PACK_DEFS[pack_name]
            ver = args.version if args.version else next_version(packs_map.get(pack_name))
            archive_name = f"{pack_name}-{ver}.tar.zst"
            archive_path = tmp_dir / archive_name
            print(f"[publishPrebuiltAssets] Packing {archive_name}...", flush=True)
            pack_tar_zst(files, archive_path)
            digest = sha256_file(archive_path)
            size_bytes = archive_path.stat().st_size
            print(
                f"[publishPrebuiltAssets] Built {archive_name}: "
                f"{size_bytes / (1024 * 1024):.2f} MiB ({size_bytes} B), sha256={digest}",
                flush=True,
            )
            built.append((pack_name, ver, archive_path, digest, size_bytes, files))

        if args.dry_run:
            print("[publishPrebuiltAssets] Dry run complete; nothing uploaded or written.", flush=True)
            return

        ensure_release(args.repo, args.tag, args.target)

        for pack_name, ver, archive_path, digest, size_bytes, files in built:
            print(f"[publishPrebuiltAssets] Uploading {archive_path.name} to {args.repo}@{args.tag}...", flush=True)
            # Intentionally omit --clobber so previously published versions remain immutable.
            subprocess.run(
                ["gh", "release", "upload", args.tag, str(archive_path), "-R", args.repo],
                check=True,
            )
            packs_map[pack_name] = {
                "version": ver,
                "name": archive_path.name,
                "sha256": digest,
                "size_bytes": size_bytes,
                "files": files,
            }

        new_manifest = {
            "repo": args.repo,
            "release_tag": args.tag,
            "packs": {k: packs_map[k] for k in sorted(packs_map.keys())},
        }
        MANIFEST_PATH.write_text(json.dumps(new_manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"[publishPrebuiltAssets] Updated {MANIFEST_PATH.relative_to(REPO_ROOT)}", flush=True)
    finally:
        shutil.rmtree(tmp_dir, ignore_errors=True)


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"[publishPrebuiltAssets] ERROR: {exc}", file=sys.stderr)
        sys.exit(1)
