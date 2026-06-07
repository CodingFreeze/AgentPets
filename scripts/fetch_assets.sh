#!/usr/bin/env bash
set -euo pipefail

# ---------------------------------------------------------------------------
# Pet sprite asset sources (all CC0 / public domain — see CREDITS.md)
# ---------------------------------------------------------------------------
# The sliced strips under Sources/AgentPets/Resources/Pets/<id>/ are the source
# of truth for runtime assets and are committed. This script (re)downloads the
# ORIGINAL packs into downloads/ (gitignored) so the strips can be regenerated
# via:  python3 scripts/slice_sprites.py scripts/sprite_recipes/<id>.json
#
# roster key        Creatures                              URL
# oga-wild-animals  fox wolf bear deer rabbit boar          https://opengameart.org/content/animated-wild-animals
#                     direct: https://opengameart.org/sites/default/files/All.zip
# oga-moikmellah    parrot                                  https://opengameart.org/content/animated-birds-32x32
# oga-rvros         slime                                   https://opengameart.org/content/pixel-art-animated-slime
# oga-scratchio     mushroom                                https://opengameart.org/content/animated-mushroom-monster-pixel-art
# oga-owlishmedia   eye                                     https://opengameart.org/content/floating-eyeball-0
# oga-letargicdev   ghost (ice spirit)                      https://opengameart.org/content/ghost-animated
# oga-amon          robot                                   https://opengameart.org/content/animated-robot
# ---------------------------------------------------------------------------

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOWNLOAD_DIR="$ROOT_DIR/downloads"
SOUND_DOWNLOAD_DIR="$ROOT_DIR/.asset-downloads/Sounds"
mkdir -p "$DOWNLOAD_DIR/wild-animals" "$SOUND_DOWNLOAD_DIR"

# Animated Wild Animals (CC0) — the one pack with a stable direct zip URL.
echo "Downloading Animated Wild Animals (CC0)"
curl -fsSL "https://opengameart.org/sites/default/files/All.zip" -o "$DOWNLOAD_DIR/wild-animals/All.zip"
unzip -q -o "$DOWNLOAD_DIR/wild-animals/All.zip" -d "$DOWNLOAD_DIR/wild-animals/unpacked"

# The other CC0 packs are single attachments on their content pages (the exact
# file URL is page-specific). Download each from its URL above into
# downloads/<pack>/ and re-run the matching recipe. See CREDITS.md for the list.
echo "For the remaining creatures, download each pack (URLs above / CREDITS.md)"
echo "into downloads/<pack>/ then run its scripts/sprite_recipes/<id>.json recipe."

# Kenney interface sounds (CC0) — runtime transition sounds.
echo "Downloading Kenney interface sounds (CC0)"
curl -fsSL "https://opengameart.org/sites/default/files/kenney_interfaceSounds.zip" \
  -o "$SOUND_DOWNLOAD_DIR/kenney_interfaceSounds.zip"
unzip -q -o "$SOUND_DOWNLOAD_DIR/kenney_interfaceSounds.zip" \
  -d "$SOUND_DOWNLOAD_DIR/kenney_interfaceSounds"

echo "Asset downloads complete."
