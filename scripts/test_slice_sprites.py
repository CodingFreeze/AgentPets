#!/usr/bin/env python3
"""
TDD tests for slice_sprites.py
Run: python3 scripts/test_slice_sprites.py
Prints OK on success, exits non-zero on failure.
"""

import json
import os
import sys
import tempfile
import shutil

# Ensure the scripts dir is importable
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, SCRIPT_DIR)

from PIL import Image

# ---------------------------------------------------------------------------
# Helper: create a synthetic solid-color grid sheet
# ---------------------------------------------------------------------------

AGENT_PET_STATES = [
    "idle", "coding", "researching", "waiting_for_user",
    "done", "blocked", "error", "long_running",
]


def make_grid_sheet(frame_w: int, frame_h: int, cols: int, rows: int) -> Image.Image:
    """
    Create a synthetic RGBA sprite sheet where each cell (r,c) is a
    solid color so we can tell cells apart if needed.
    Sheet dimensions: (cols*frame_w) x (rows*frame_h)
    """
    sheet = Image.new("RGBA", (cols * frame_w, rows * frame_h), (0, 0, 0, 0))
    colors = [
        (255, 0, 0, 255),   # row 0 red
        (0, 255, 0, 255),   # row 1 green
        (0, 0, 255, 255),   # row 2 blue
    ]
    for r in range(rows):
        color = colors[r % len(colors)]
        for c in range(cols):
            cell = Image.new("RGBA", (frame_w, frame_h), color)
            sheet.paste(cell, (c * frame_w, r * frame_h))
    return sheet


def make_per_file_strip(frame_w: int, frame_h: int, n_frames: int, color=(200, 100, 50, 255)) -> Image.Image:
    """
    Create a single-row horizontal strip of n_frames non-square cells.
    """
    strip = Image.new("RGBA", (frame_w * n_frames, frame_h), (0, 0, 0, 0))
    for i in range(n_frames):
        cell = Image.new("RGBA", (frame_w, frame_h), color)
        strip.paste(cell, (i * frame_w, 0))
    return strip


# ---------------------------------------------------------------------------
# Import the slicer (must be importable without side effects)
# ---------------------------------------------------------------------------

try:
    import slice_sprites as slicer
except ImportError as e:
    print(f"FAIL: cannot import slice_sprites — {e}")
    sys.exit(1)


# ---------------------------------------------------------------------------
# TEST 1: Grid mode — square cells, 2 rows (idle/walk), outputScale=2
# ---------------------------------------------------------------------------

def test_grid_mode():
    FRAME_W, FRAME_H = 8, 8  # square cells already
    COLS = 3
    ROWS = 2
    OUTPUT_SCALE = 2

    with tempfile.TemporaryDirectory() as tmpdir:
        # Write synthetic sheet
        sheet_path = os.path.join(tmpdir, "sheet.png")
        sheet = make_grid_sheet(FRAME_W, FRAME_H, COLS, ROWS)
        sheet.save(sheet_path)

        output_dir = os.path.join(tmpdir, "out_grid")
        os.makedirs(output_dir, exist_ok=True)

        recipe = {
            "id": "test-grid",
            "displayName": "Test Grid",
            "source": sheet_path,
            "frameWidth": FRAME_W,
            "frameHeight": FRAME_H,
            "outputScale": OUTPUT_SCALE,
            "scale": 1,
            "outputDir": output_dir,
            "clips": {
                "idle": {"row": 0, "frames": COLS, "fps": 6, "loop": True},
                "walk": {"row": 1, "frames": COLS, "fps": 8, "loop": True},
            },
            "states": {
                "idle": "idle",
                "coding": "walk",
                "researching": "walk",
                "waiting_for_user": "idle",
                "done": "idle",
                "blocked": "idle",
                "error": "idle",
                "long_running": "walk",
            },
        }

        slicer.process_recipe(recipe)

        # --- Assert idle.png dimensions ---
        idle_path = os.path.join(output_dir, "idle.png")
        assert os.path.exists(idle_path), f"idle.png missing at {idle_path}"
        idle_img = Image.open(idle_path)
        # Side per frame after square-pad+scale: max(8,8)=8, *2=16
        expected_side = max(FRAME_W, FRAME_H) * OUTPUT_SCALE
        expected_w = COLS * expected_side
        expected_h = expected_side
        assert idle_img.size == (expected_w, expected_h), (
            f"idle.png expected {(expected_w, expected_h)}, got {idle_img.size}"
        )

        # --- Assert walk.png exists ---
        walk_path = os.path.join(output_dir, "walk.png")
        assert os.path.exists(walk_path), "walk.png missing"
        walk_img = Image.open(walk_path)
        assert walk_img.size == (COLS * expected_side, expected_side), (
            f"walk.png size mismatch: {walk_img.size}"
        )

        # --- Assert manifest ---
        manifest_path = os.path.join(output_dir, "manifest.json")
        assert os.path.exists(manifest_path), "manifest.json missing"
        with open(manifest_path) as f:
            manifest = json.load(f)

        # All 8 AgentPetState keys present
        for state in AGENT_PET_STATES:
            assert state in manifest["clips"], f"state '{state}' missing from manifest clips"

        # frameWidth == frameHeight
        assert manifest["frameWidth"] == manifest["frameHeight"], (
            f"frameWidth {manifest['frameWidth']} != frameHeight {manifest['frameHeight']}"
        )
        assert manifest["frameWidth"] == expected_side, (
            f"frameWidth expected {expected_side}, got {manifest['frameWidth']}"
        )

        # defaultClip present
        assert manifest["defaultClip"] == "idle"
        # appearanceId
        assert manifest["appearanceId"] == "test-grid"

        print("  [PASS] test_grid_mode")


# ---------------------------------------------------------------------------
# TEST 2: Per-file mode — NON-square frames (10x6), outputScale=2
# ---------------------------------------------------------------------------

def test_per_file_mode():
    FRAME_W, FRAME_H = 10, 6   # non-square: side = max(10,6) = 10
    N_FRAMES = 3
    OUTPUT_SCALE = 2

    with tempfile.TemporaryDirectory() as tmpdir:
        # Write synthetic non-square strip (30x6)
        idle_strip_path = os.path.join(tmpdir, "TestAnimal_Idle.png")
        strip = make_per_file_strip(FRAME_W, FRAME_H, N_FRAMES, color=(80, 160, 240, 255))
        strip.save(idle_strip_path)

        # Verify the synthetic strip is indeed non-square
        assert strip.size == (FRAME_W * N_FRAMES, FRAME_H), (
            f"Synthetic strip wrong: {strip.size}"
        )

        output_dir = os.path.join(tmpdir, "out_perfile")
        os.makedirs(output_dir, exist_ok=True)

        recipe = {
            "id": "test-perfile",
            "displayName": "Test Per-File",
            "outputScale": OUTPUT_SCALE,
            "scale": 1,
            "outputDir": output_dir,
            "clips": {
                "idle": {
                    "source": idle_strip_path,
                    "frames": N_FRAMES,
                    "fps": 6,
                    "loop": True,
                },
            },
            "states": {
                "idle": "idle",
                "coding": "idle",
                "researching": "idle",
                "waiting_for_user": "idle",
                "done": "idle",
                "blocked": "idle",
                "error": "idle",
                "long_running": "idle",
            },
        }

        slicer.process_recipe(recipe)

        # --- Assert output idle.png is square ---
        out_idle = os.path.join(output_dir, "idle.png")
        assert os.path.exists(out_idle), "idle.png missing (per-file mode)"
        img = Image.open(out_idle)

        # side = max(10, 6) = 10 * outputScale=2 = 20
        expected_side = max(FRAME_W, FRAME_H) * OUTPUT_SCALE
        expected_w = N_FRAMES * expected_side
        expected_h = expected_side
        assert img.size == (expected_w, expected_h), (
            f"Per-file idle.png: expected {(expected_w, expected_h)}, got {img.size}"
        )

        # --- Assert manifest frameWidth == frameHeight ---
        manifest_path = os.path.join(output_dir, "manifest.json")
        assert os.path.exists(manifest_path), "manifest.json missing"
        with open(manifest_path) as f:
            manifest = json.load(f)

        assert manifest["frameWidth"] == manifest["frameHeight"], (
            f"Non-square pad failed: frameWidth={manifest['frameWidth']}, frameHeight={manifest['frameHeight']}"
        )
        assert manifest["frameWidth"] == expected_side, (
            f"frameWidth expected {expected_side}, got {manifest['frameWidth']}"
        )

        # All 8 states present
        for state in AGENT_PET_STATES:
            assert state in manifest["clips"], f"state '{state}' missing (per-file mode)"

        # done should default loop=False
        assert manifest["clips"]["done"]["loop"] is False, "done clip should have loop=False"

        print("  [PASS] test_per_file_mode")


# ---------------------------------------------------------------------------
# TEST 3: Square-pad centering — verify transparent padding
# ---------------------------------------------------------------------------

def test_square_pad_transparency():
    """
    Given a 4x2 frame (w=4, h=2), square-pad to side=4 should place a
    2px row of transparent pixels at top and bottom, with the original
    pixels centered.
    """
    FRAME_W, FRAME_H = 4, 2
    OUTPUT_SCALE = 1  # no scaling so pixel math is easy
    N_FRAMES = 1

    with tempfile.TemporaryDirectory() as tmpdir:
        strip_path = os.path.join(tmpdir, "tiny.png")
        # fully opaque green strip
        strip = Image.new("RGBA", (FRAME_W, FRAME_H), (0, 255, 0, 255))
        strip.save(strip_path)

        output_dir = os.path.join(tmpdir, "out_pad")
        os.makedirs(output_dir, exist_ok=True)

        recipe = {
            "id": "test-pad",
            "displayName": "Test Pad",
            "outputScale": OUTPUT_SCALE,
            "scale": 1,
            "outputDir": output_dir,
            "clips": {
                "idle": {"source": strip_path, "frames": N_FRAMES, "fps": 6, "loop": True},
            },
            "states": {state: "idle" for state in AGENT_PET_STATES},
        }

        slicer.process_recipe(recipe)

        out_img = Image.open(os.path.join(output_dir, "idle.png"))
        # side = max(4,2)*1 = 4; strip = 4x4 (1 frame)
        assert out_img.size == (4, 4), f"Expected 4x4, got {out_img.size}"

        # Row 0 (top pad) should be transparent
        top_row = [out_img.getpixel((x, 0)) for x in range(4)]
        for px in top_row:
            assert px[3] == 0, f"Top pad should be transparent, got alpha={px[3]}"

        # Row 1 (center) should be opaque green
        center_row = [out_img.getpixel((x, 1)) for x in range(4)]
        for px in center_row:
            assert px[1] == 255 and px[3] == 255, f"Center row should be opaque green, got {px}"

        print("  [PASS] test_square_pad_transparency")


# ---------------------------------------------------------------------------
# TEST 4: Grid mode + per-file mode co-existing in one recipe
# ---------------------------------------------------------------------------

def test_mixed_recipe():
    """
    A recipe that has a top-level source (grid) for some clips and
    per-file sources for others. Technically this exercises the mixed-
    dispatch path in process_recipe.
    """
    GRID_FW, GRID_FH = 6, 6
    PERFILE_FW, PERFILE_FH = 8, 4   # non-square

    with tempfile.TemporaryDirectory() as tmpdir:
        # Build a 3x1 grid sheet (1 row, 3 cols)
        sheet_path = os.path.join(tmpdir, "grid.png")
        sheet = make_grid_sheet(GRID_FW, GRID_FH, 3, 1)
        sheet.save(sheet_path)

        # Build a per-file strip
        strip_path = os.path.join(tmpdir, "run.png")
        strip = make_per_file_strip(PERFILE_FW, PERFILE_FH, 4)
        strip.save(strip_path)

        output_dir = os.path.join(tmpdir, "out_mixed")
        os.makedirs(output_dir, exist_ok=True)

        recipe = {
            "id": "test-mixed",
            "displayName": "Test Mixed",
            "source": sheet_path,
            "frameWidth": GRID_FW,
            "frameHeight": GRID_FH,
            "outputScale": 1,
            "scale": 1,
            "outputDir": output_dir,
            "clips": {
                "idle": {"row": 0, "frames": 3, "fps": 6, "loop": True},
                "run": {"source": strip_path, "frames": 4, "fps": 10, "loop": True},
            },
            "states": {state: "idle" for state in AGENT_PET_STATES},
        }
        recipe["states"]["coding"] = "run"

        slicer.process_recipe(recipe)

        # global_side_raw = max(max(6,6), max(8,4)) = max(6, 8) = 8, scale=1 → side=8
        global_side = 8

        # idle clip: 3 frames, each padded to global_side=8 → 24x8
        idle_img = Image.open(os.path.join(output_dir, "idle.png"))
        assert idle_img.size == (3 * global_side, global_side), (
            f"idle size wrong: expected {(3 * global_side, global_side)}, got {idle_img.size}"
        )

        # run clip: 4 frames, each padded to global_side=8 → 32x8
        run_img = Image.open(os.path.join(output_dir, "run.png"))
        assert run_img.size == (4 * global_side, global_side), (
            f"run size wrong: expected {(4 * global_side, global_side)}, got {run_img.size}"
        )

        manifest_path = os.path.join(output_dir, "manifest.json")
        with open(manifest_path) as f:
            manifest = json.load(f)
        # All clips share the same global cell side, so manifest frameWidth == frameHeight == global_side.
        assert manifest["frameWidth"] == manifest["frameHeight"], "frameWidth != frameHeight"
        assert manifest["frameWidth"] == global_side, (
            f"manifest frameWidth expected {global_side}, got {manifest['frameWidth']}"
        )

        print("  [PASS] test_mixed_recipe")


# ---------------------------------------------------------------------------
# Run all tests
# ---------------------------------------------------------------------------

def main():
    print("Running sprite slicer tests...")
    tests = [
        test_grid_mode,
        test_per_file_mode,
        test_square_pad_transparency,
        test_mixed_recipe,
    ]
    failures = []
    for test_fn in tests:
        try:
            test_fn()
        except Exception as e:
            print(f"  [FAIL] {test_fn.__name__}: {e}")
            import traceback
            traceback.print_exc()
            failures.append(test_fn.__name__)

    if failures:
        print(f"\nFAILED: {len(failures)} test(s): {', '.join(failures)}")
        sys.exit(1)
    else:
        print(f"\nOK — all {len(tests)} tests passed")
        sys.exit(0)


if __name__ == "__main__":
    main()
