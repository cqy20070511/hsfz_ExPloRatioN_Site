#!/usr/bin/env python3
"""Pack and publish versioned offline prebuilt assets to a GitHub Release.

Stores heavy/non-reproducible binary assets (VoxelGI core, AI model weights) as
immutable versioned attachments on a dedicated prerelease tag (default:
`godot-assets`), keeping them completely out of Git history.

Usage:
  python3 tools/publishPrebuiltAssets.py [--pack all|gi-and-ai] [--version vN] [--dry-run]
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
    "gi-and-ai": [
        "godot/assets/gi/campus_lm_day.res",
        "godot/assets/gi/campus_lm_night.res",
        "godot/assets/ui/fonts/campus_ui.ttf",
        "godot/assets/models/douzero_wp_fp16.bin",
        "godot/assets/models/generals_ffa_fp16.bin",
    ],
    "build-fonts": [
        ".cache/fonts/LXGWWenKaiScreen.ttf",
    ],
}


def prepare_fonts() -> None:
    """Build subsetted bundled UI font (思源黑体 Regular) and fetch offline LXGW WenKai Screen."""
    import urllib.request
    from fontTools.ttLib import TTCollection, TTFont
    from fontTools.varLib import instancer
    from fontTools import subset

    cache_dir = REPO_ROOT / ".cache" / "fonts"
    cache_dir.mkdir(parents=True, exist_ok=True)
    ui_out = REPO_ROOT / "godot" / "assets" / "ui" / "fonts" / "campus_ui.ttf"
    ui_out.parent.mkdir(parents=True, exist_ok=True)

    # 1. Offline LXGW WenKai Screen (SIL OFL 1.1) for exportCpp.cjs map & 3D plaques (+0 B in .pck)
    wk_out = cache_dir / "LXGWWenKaiScreen.ttf"
    if not (wk_out.is_file() and wk_out.stat().st_size > 100_000):
        urls = [
            "https://github.com/lxgw/LxgwWenKai-Screen/releases/latest/download/LXGWWenKaiScreen.ttf",
        ]
        try:
            api_req = urllib.request.Request(
                "https://api.github.com/repos/lxgw/LxgwWenKai-Screen/releases/latest",
                headers={"User-Agent": "hsfz-asset-builder"},
            )
            with urllib.request.urlopen(api_req, timeout=20) as resp:
                rel = json.loads(resp.read().decode("utf-8"))
                for asset in rel.get("assets", []):
                    aname = str(asset.get("name", ""))
                    if aname.lower().endswith(".ttf") and "screen" in aname.lower():
                        dl = str(asset.get("browser_download_url", ""))
                        if dl and dl not in urls:
                            urls.insert(0, dl)
        except Exception as exc:
            print(f"[prepareFonts] GitHub API lookup skipped: {exc}", flush=True)

        downloaded = False
        for url in urls:
            try:
                print(f"[prepareFonts] Downloading {url}...", flush=True)
                req = urllib.request.Request(url, headers={"User-Agent": "hsfz-asset-builder"})
                with urllib.request.urlopen(req, timeout=90) as resp:
                    data = resp.read()
                if len(data) > 500_000 and data[:4] in (b"\x00\x01\x00\x00", b"OTTO", b"true"):
                    wk_out.write_bytes(data)
                    print(f"[prepareFonts] Saved {wk_out.relative_to(REPO_ROOT)} ({len(data)/1048576:.2f} MiB)", flush=True)
                    downloaded = True
                    break
            except Exception as exc:
                print(f"[prepareFonts] Download failed for {url}: {exc}", flush=True)
        if not downloaded:
            raise RuntimeError("Failed to download LXGWWenKaiScreen.ttf")
    else:
        print(f"[prepareFonts] Cached {wk_out.relative_to(REPO_ROOT)} ({wk_out.stat().st_size/1048576:.2f} MiB)", flush=True)

    # 2. Bundled UI font: 思源黑体 / Noto Sans CJK SC Regular instantiated & subsetted
    chars: set[str] = set()
    # ASCII printable + Roman numerals + common punctuation/arrows/symbols
    for cp in list(range(0x20, 0x7F)) + list(range(0x2000, 0x2070)) + list(range(0x2160, 0x2180)) \
            + list(range(0x2190, 0x2200)) + list(range(0x25A0, 0x27C0)) \
            + list(range(0x3000, 0x3040)) + list(range(0xFF00, 0xFFF0)):
        chars.add(chr(cp))
    # All 6,763 GB2312 Level 1+2 Hanzi
    for b1 in range(0xB0, 0xF8):
        for b2 in range(0xA1, 0xFF):
            try:
                chars.add(bytes([b1, b2]).decode("gb2312"))
            except UnicodeDecodeError:
                pass
    # Scan every character used across repo GDScript, JS, and campus JSON data
    for pat in ("godot/scripts/**/*.gd", "work/v8/src/**/*.js", "godot/assets/data/*.json"):
        for fp in REPO_ROOT.glob(pat):
            try:
                txt = fp.read_text(encoding="utf-8", errors="ignore")
                for ch in txt:
                    if ord(ch) >= 0x20:
                        chars.add(ch)
            except Exception:
                pass

    vf_ttc = Path("/usr/share/fonts/google-noto-sans-cjk-vf-fonts/NotoSansCJK-VF.ttc")
    src_font: TTFont | None = None
    if vf_ttc.is_file():
        ttc = TTCollection(str(vf_ttc))
        sc_idx = -1
        for i, f in enumerate(ttc.fonts):
            nm = " ".join(r.toUnicode() for r in f["name"].names if r.nameID in (1, 4, 6))
            if "SC" in nm and "Mono" not in nm:
                sc_idx = i
                break
        if sc_idx < 0:
            raise RuntimeError("Could not locate Noto Sans CJK SC inside NotoSansCJK-VF.ttc")
        print(f"[prepareFonts] Extracting Noto Sans CJK SC (index={sc_idx}) from {vf_ttc}...", flush=True)
        src_font = ttc.fonts[sc_idx]
        if "fvar" in src_font:
            print("[prepareFonts] Instantiating static wght=400...", flush=True)
            src_font = instancer.instantiateVariableFont(src_font, {"wght": 400}, inplace=False)
    else:
        raise RuntimeError(f"Missing local NotoSansCJK-VF.ttc at {vf_ttc}")

    tmp_full = cache_dir / "noto_sc_static_400.otf"
    src_font.save(str(tmp_full))

    opts = subset.Options()
    opts.layout_features = ["kern", "liga", "tnum"]
    opts.name_IDs = [0, 1, 2, 3, 4, 5, 6]
    opts.name_legacy = True
    opts.hinting = False
    opts.desubroutinize = False
    opts.notdef_glyph = True
    opts.notdef_outline = True
    opts.recommended_glyphs = True
    opts.drop_tables += ["DSIG", "vhea", "vmtx", "VORG", "BASE"]

    f_sub = subset.load_font(str(tmp_full), opts)
    subsetter = subset.Subsetter(options=opts)
    subsetter.populate(unicodes=[ord(c) for c in chars])
    subsetter.subset(f_sub)
    subset.save_font(f_sub, str(ui_out), opts)
    print(
        f"[prepareFonts] Wrote {ui_out.relative_to(REPO_ROOT)} "
        f"({ui_out.stat().st_size/1048576:.2f} MiB, {len(chars)} target chars)",
        flush=True,
    )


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
            "Versioned offline prebuilt assets (VoxelGI, AI models) consumed by Godot Release CI. "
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
    parser.add_argument("--prepare-fonts", action="store_true", help="Prepare subsetted UI font & offline WenKai map font")
    parser.add_argument("--dry-run", action="store_true", help="Build archives and print hashes without uploading")
    args = parser.parse_args()

    if args.prepare_fonts:
        prepare_fonts()
        return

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
