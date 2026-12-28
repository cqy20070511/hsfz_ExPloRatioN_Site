#!/usr/bin/env python3
"""One-command asset & import pipeline for the Godot 4.7 Forward+ edition.

Pipeline order:
  1. prepareCc0Trees.py (if missing or --force-trees)
  2. node work/v8/exportCpp.cjs (unless --skip-export)
  3. node work/v8/bakeStudents.cjs --out work/v8/cppExport (only with --with-students)
  4. prepareDouzeroWeights.py (if missing or --force-douzero)
  5. python3 tools/buildGodotAssets.py (forwarding --force / --with-students)
  6. <godot-bin> --headless --path godot --import (unless --skip-import)
  7. <godot-bin> --headless --path godot -- --physics-test (only with --test)

Usage:
  python3 tools/buildAllGodot.py [--test] [--skip-trees] [--skip-export] ...
"""
import argparse
import os
import subprocess
import sys
import time
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
TOOLS_DIR = REPO_ROOT / "tools"
WORK_DIR = REPO_ROOT / "work"
EXPORT_DIR = WORK_DIR / "v8" / "cppExport"
CC0_META = REPO_ROOT / ".cache" / "cc0_trees" / "cc0_trees_meta.json"
DOUZERO_BIN = REPO_ROOT / "godot" / "assets" / "models" / "douzero_wp_fp16.bin"


def run_step(label: str, cmd: list[str], cwd: Path = REPO_ROOT, env: dict[str, str] | None = None) -> None:
    print(f"\n[buildAllGodot] === {label} ===", flush=True)
    print(f"[buildAllGodot] $ {' '.join(cmd)}", flush=True)
    t0 = time.time()
    result = subprocess.run(cmd, cwd=str(cwd), env=env)
    if result.returncode != 0:
        raise SystemExit(f"[buildAllGodot] FAILED ({result.returncode}): {label}")
    print(f"[buildAllGodot] OK ({time.time() - t0:.2f} s): {label}", flush=True)


def main() -> None:
    parser = argparse.ArgumentParser(description="Build and import Godot 4.7 campus assets.")
    parser.add_argument("--force", action="store_true", help="Force texture/asset rebuild in buildGodotAssets.py")
    parser.add_argument("--skip-trees", action="store_true", help="Skip Poly Haven CC0 tree download/prep")
    parser.add_argument("--use-cc0-trees", action="store_true", help="Use Poly Haven CC0 scanned trees instead of procedural Web v8 trees")
    parser.add_argument("--force-trees", action="store_true", help="Force CC0 tree rebuild even if cached")
    parser.add_argument("--skip-export", action="store_true", help="Skip headless Chrome export (exportCpp.cjs)")
    parser.add_argument("--skip-douzero", action="store_true", help="Skip DouZero FP16 weight download/conversion")
    parser.add_argument("--force-douzero", action="store_true", help="Force DouZero weight rebuild even if present")
    parser.add_argument("--with-students", action="store_true", help="Bake and copy optional student crowd data")
    parser.add_argument("--skip-import", action="store_true", help="Skip Godot headless --import")
    parser.add_argument("--test", action="store_true", help="Run Godot headless --physics-test at the end")
    parser.add_argument("--godot-bin", default="godot", help="Path or name of Godot 4.7 executable")
    args = parser.parse_args()

    t_start = time.time()
    py = sys.executable

    if (args.use_cc0_trees or args.force_trees) and not args.skip_trees and (args.force_trees or not CC0_META.exists()):
        run_step("Prepare CC0 3D trees", [py, str(TOOLS_DIR / "prepareCc0Trees.py")])
    else:
        print("[buildAllGodot] Skip: CC0 3D trees (procedural default, cached, or --skip-trees)", flush=True)

    if not args.skip_export:
        export_env = {**os.environ, "USE_CC0_TREES": "1"} if args.use_cc0_trees else None
        run_step("Export parametric campus (exportCpp.cjs)", ["node", str(WORK_DIR / "v8" / "exportCpp.cjs")], env=export_env)
    else:
        print("[buildAllGodot] Skip: exportCpp.cjs (--skip-export)", flush=True)

    if args.with_students:
        run_step(
            "Bake optional student crowd data",
            ["node", str(WORK_DIR / "v8" / "bakeStudents.cjs"), "--out", str(EXPORT_DIR)],
        )

    if not args.skip_douzero and (args.force_douzero or not DOUZERO_BIN.exists()):
        run_step("Prepare DouZero FP16 weights", [py, str(TOOLS_DIR / "prepareDouzeroWeights.py")])
    else:
        print("[buildAllGodot] Skip: DouZero FP16 weights (present or --skip-douzero)", flush=True)

    build_cmd = [py, str(TOOLS_DIR / "buildGodotAssets.py")]
    if args.force:
        build_cmd.append("--force")
    if args.with_students:
        build_cmd.append("--with-students")
    run_step("Build Godot assets (buildGodotAssets.py)", build_cmd)

    if not args.skip_import:
        run_step(
            "Godot headless import",
            [args.godot_bin, "--headless", "--path", str(REPO_ROOT / "godot"), "--import"],
        )
    else:
        print("[buildAllGodot] Skip: Godot --import (--skip-import)", flush=True)

    if args.test:
        run_step(
            "Godot headless physics test",
            [args.godot_bin, "--headless", "--path", str(REPO_ROOT / "godot"), "--", "--physics-test"],
        )

    print(f"\n[buildAllGodot] Pipeline completed in {time.time() - t_start:.2f} s", flush=True)


if __name__ == "__main__":
    main()
