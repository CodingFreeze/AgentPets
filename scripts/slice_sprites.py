#!/usr/bin/env python3
"""
slice_sprites.py — Dual-mode sprite-sheet slicer for AgentPets.

Converts third-party sprites into the project's horizontal-strip +
state-keyed manifest format.

Supports two input modes:
  • per-clip-file (OGA animals): each animation is its own horizontal PNG strip.
    A clip entry has: source, frames, fps, loop.
  • grid mode (itch packs): all clips share a single source sheet;
    each clip entry has: row, frames, fps, loop.

All output frames are square-padded to max(w,h) then upscaled by outputScale
using NEAREST (pixel-perfect).

Usage:
    python3 scripts/slice_sprites.py <recipe.json> [<recipe2.json> ...]

Recipe schema:
{
  "id": "fox",
  "displayName": "Fox",
  "outputScale": 2,          // default 1
  "scale": 1,                // written to manifest as-is
  "outputDir": "...",        // default Sources/AgentPets/Resources/Pets/<id>

  // Grid-mode top-level source (optional):
  "source": "path/to/sheet.png",
  "frameWidth": 64,
  "frameHeight": 36,

  "clips": {
    // Per-file clip: has "source"
    "idle": {"source": "path/Fox_Idle.png", "frames": 6, "fps": 6, "loop": true},
    // Grid clip: has "row"
    "walk": {"row": 0, "frames": 8, "fps": 8, "loop": true}
  },
  "states": {
    "idle": "idle",
    "coding": "run",
    ...  // all 8 AgentPetState values
  }
}
"""

import json
import os
import sys

from PIL import Image

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------

AGENT_PET_STATES = [
    "idle",
    "coding",
    "researching",
    "waiting_for_user",
    "done",
    "blocked",
    "error",
    "long_running",
]

DEFAULT_OUTPUT_ROOT = "Sources/AgentPets/Resources/Pets"


# ---------------------------------------------------------------------------
# Core helpers
# ---------------------------------------------------------------------------


def square_pad_frame(frame: Image.Image) -> Image.Image:
    """
    Square-pad a frame to side = max(w, h), centered on transparent RGBA.
    Returns a new Image.  If already square, returns unchanged.
    """
    w, h = frame.size
    side = max(w, h)
    return square_pad_to(frame, side)


def square_pad_to(frame: Image.Image, target_side: int) -> Image.Image:
    """
    Pad a frame to (target_side × target_side), centered on transparent RGBA.
    Returns a new Image.  If already the right size, converts to RGBA only.
    """
    frame_rgba = frame.convert("RGBA")
    w, h = frame_rgba.size
    if w == target_side and h == target_side:
        return frame_rgba

    padded = Image.new("RGBA", (target_side, target_side), (0, 0, 0, 0))
    offset_x = (target_side - w) // 2
    offset_y = (target_side - h) // 2
    padded.paste(frame_rgba, (offset_x, offset_y))
    return padded


def upscale_nearest(img: Image.Image, scale: int) -> Image.Image:
    """Upscale an image by integer factor using NEAREST (pixel-preserving)."""
    if scale == 1:
        return img
    w, h = img.size
    return img.resize((w * scale, h * scale), Image.NEAREST)


def extract_frames_from_strip(strip: Image.Image, n_frames: int):
    """
    Slice a single-row horizontal strip into n_frames individual frames.
    Frame width is derived as strip.width // n_frames.
    """
    strip_w, strip_h = strip.size
    frame_w = strip_w // n_frames
    frame_h = strip_h
    frames = []
    for i in range(n_frames):
        box = (i * frame_w, 0, (i + 1) * frame_w, frame_h)
        frames.append(strip.crop(box))
    return frames, frame_w, frame_h


def extract_frames_from_grid(sheet: Image.Image, row: int, n_frames: int,
                              frame_w: int, frame_h: int):
    """
    Slice n_frames frames from a specific row of a grid sprite sheet.
    """
    y_start = row * frame_h
    frames = []
    for i in range(n_frames):
        box = (i * frame_w, y_start, (i + 1) * frame_w, y_start + frame_h)
        frames.append(sheet.crop(box))
    return frames


def build_strip(frames) -> Image.Image:
    """
    Assemble a list of same-size frames into a single horizontal strip.
    All frames must have the same dimensions.
    """
    assert frames, "Cannot build strip from empty frame list"
    w, h = frames[0].size
    strip = Image.new("RGBA", (w * len(frames), h), (0, 0, 0, 0))
    for i, frame in enumerate(frames):
        strip.paste(frame, (i * w, 0))
    return strip


# ---------------------------------------------------------------------------
# Main recipe processor
# ---------------------------------------------------------------------------


def process_recipe(recipe: dict, base_dir: str = ".") -> None:
    """
    Process a single recipe dict.

    base_dir: used to resolve relative paths in the recipe.
    """
    pet_id = recipe["id"]
    display_name = recipe.get("displayName", pet_id)
    output_scale = int(recipe.get("outputScale", 1))
    manifest_scale = recipe.get("scale", 1)

    # Resolve output directory
    if "outputDir" in recipe:
        output_dir = recipe["outputDir"]
        if not os.path.isabs(output_dir):
            output_dir = os.path.join(base_dir, output_dir)
    else:
        output_dir = os.path.join(base_dir, DEFAULT_OUTPUT_ROOT, pet_id)
    os.makedirs(output_dir, exist_ok=True)

    # Load top-level grid sheet if present
    grid_sheet: Image.Image | None = None
    grid_frame_w: int = 0
    grid_frame_h: int = 0

    if "source" in recipe:
        grid_src = recipe["source"]
        if not os.path.isabs(grid_src):
            grid_src = os.path.join(base_dir, grid_src)
        grid_sheet = Image.open(grid_src).convert("RGBA")
        grid_frame_w = int(recipe["frameWidth"])
        grid_frame_h = int(recipe["frameHeight"])

    clips_def = recipe.get("clips", {})
    states_map = recipe.get("states", {})

    # Track processed clips: clip_name -> (side_after_scale, n_frames, fps, loop)
    processed_clips: dict[str, tuple[int, int, float, bool]] = {}

    # Collect all distinct clip names referenced by states
    referenced_clips: set[str] = set(states_map.values())
    # Also include all clips defined in the recipe (some may be defined but not
    # mapped to a state — still build them so the caller can use them)
    all_clip_names = set(clips_def.keys()) | referenced_clips

    # --- Pass 1: determine raw (w, h) per clip to compute the global cell side ---
    # global_side_raw = max over ALL clips of max(frameW, frameH).
    # Every clip's frames will be padded to this single square so the manifest
    # can declare a single frameWidth/frameHeight that is valid for every strip.
    clip_raw_dims: dict[str, tuple[int, int]] = {}  # clip_name -> (raw_fw, raw_fh)
    for clip_name in sorted(all_clip_names):
        if clip_name not in clips_def:
            continue
        clip_def = clips_def[clip_name]
        if "source" in clip_def:
            src = clip_def["source"]
            if not os.path.isabs(src):
                src = os.path.join(base_dir, src)
            img = Image.open(src)
            n = int(clip_def["frames"])
            raw_fw = img.width // n
            raw_fh = img.height
        elif "row" in clip_def:
            raw_fw, raw_fh = grid_frame_w, grid_frame_h
        else:
            raise ValueError(
                f"Clip '{clip_name}' must have either 'source' (per-file) or 'row' (grid)."
            )
        clip_raw_dims[clip_name] = (raw_fw, raw_fh)

    if clip_raw_dims:
        global_side_raw = max(max(fw, fh) for fw, fh in clip_raw_dims.values())
    else:
        global_side_raw = 1

    # --- Pass 2: slice + pad to global_side_raw + upscale + write ---
    for clip_name in sorted(all_clip_names):
        if clip_name not in clips_def:
            # A state references a clip not defined — skip gracefully
            continue

        clip_def = clips_def[clip_name]
        n_frames = int(clip_def["frames"])
        fps = clip_def.get("fps", 8)
        loop = bool(clip_def.get("loop", True))

        # --- Determine source mode ---
        if "source" in clip_def:
            # Per-file strip mode
            src = clip_def["source"]
            if not os.path.isabs(src):
                src = os.path.join(base_dir, src)
            strip_img = Image.open(src).convert("RGBA")
            raw_frames, raw_fw, raw_fh = extract_frames_from_strip(strip_img, n_frames)

        elif "row" in clip_def:
            # Grid mode
            if grid_sheet is None:
                raise ValueError(
                    f"Clip '{clip_name}' uses grid mode (has 'row') but no top-level "
                    f"'source' is defined in the recipe."
                )
            row = int(clip_def["row"])
            raw_frames = extract_frames_from_grid(
                grid_sheet, row, n_frames, grid_frame_w, grid_frame_h
            )
            raw_fw, raw_fh = grid_frame_w, grid_frame_h

        else:
            raise ValueError(
                f"Clip '{clip_name}' must have either 'source' (per-file) or 'row' (grid)."
            )

        # --- Pad all frames to global_side_raw, then upscale ---
        processed_frames = []
        for frame in raw_frames:
            padded = square_pad_to(frame, global_side_raw)
            scaled = upscale_nearest(padded, output_scale)
            processed_frames.append(scaled)

        side_scaled = global_side_raw * output_scale

        # --- Assemble output strip ---
        out_strip = build_strip(processed_frames)
        out_path = os.path.join(output_dir, f"{clip_name}.png")
        out_strip.save(out_path)

        processed_clips[clip_name] = (side_scaled, n_frames, fps, loop)

    # ---------------------------------------------------------------------------
    # Build manifest
    # ---------------------------------------------------------------------------

    # All clips were padded to global_side_raw → all strips share the same cell side.
    # global_side_scaled is the definitive frameWidth/frameHeight for the manifest.
    global_side_scaled = global_side_raw * output_scale

    manifest_clips: dict = {}
    for state in AGENT_PET_STATES:
        clip_name = states_map.get(state)

        # Fallback chain: states[state] → "idle" → first defined clip
        if clip_name not in processed_clips:
            clip_name = "idle" if "idle" in processed_clips else (
                sorted(processed_clips.keys())[0] if processed_clips else None
            )

        if clip_name is None:
            continue

        _side_scaled, n_frames, fps, orig_loop = processed_clips[clip_name]

        # Per spec: "loop default = state != 'done'"
        # The "done" state is always non-looping regardless of the clip's own loop flag.
        if state == "done":
            loop_val = False
        else:
            loop_val = orig_loop

        manifest_clips[state] = {
            "file": f"{clip_name}.png",
            "frames": n_frames,
            "fps": fps,
            "loop": loop_val,
        }

    manifest = {
        "appearanceId": pet_id,
        "displayName": display_name,
        "frameWidth": global_side_scaled,
        "frameHeight": global_side_scaled,
        "scale": manifest_scale,
        "defaultClip": "idle",
        "clips": manifest_clips,
    }

    manifest_path = os.path.join(output_dir, "manifest.json")
    with open(manifest_path, "w") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")

    # Summary
    clip_list = ", ".join(sorted(processed_clips.keys()))
    print(
        f"[slice_sprites] {pet_id}: {len(processed_clips)} clips ({clip_list}) "
        f"→ {output_dir}  [side={global_side_scaled}px, scale={output_scale}x]"
    )


# ---------------------------------------------------------------------------
# CLI entry point
# ---------------------------------------------------------------------------


def main(argv=None):
    if argv is None:
        argv = sys.argv[1:]

    if not argv:
        print("Usage: python3 scripts/slice_sprites.py <recipe.json> [...]")
        sys.exit(1)

    # Recipe `source`/`outputDir` paths are resolved relative to the current
    # working directory (run the slicer from the repo root), so recipes use
    # repo-root-relative paths like "downloads/..." and "Sources/...".
    base_dir = os.getcwd()
    for recipe_path in argv:
        recipe_path = os.path.abspath(recipe_path)
        if not os.path.exists(recipe_path):
            print(f"ERROR: recipe not found: {recipe_path}")
            sys.exit(1)

        with open(recipe_path) as f:
            recipe = json.load(f)

        process_recipe(recipe, base_dir=base_dir)


if __name__ == "__main__":
    main()
