#!/usr/bin/env bash
# Re-download the third-party (CC0 / OFL) source assets used by LayeKesh.
# Usage:  bash tools/fetch_assets.sh /tmp/dl
# Then:   python3 tools/prep_textures.py /tmp/dl   (needs Pillow)
#
# All files come from Poly Haven (CC0) and the Vazirmatn font project (OFL 1.1).
set -euo pipefail

DL="${1:-/tmp/dl}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mkdir -p "$DL/fonts" "$ROOT/assets/sky" "$ROOT/assets/fonts"

# --- Poly Haven: Asphalt 06 + Leafy Grass (2k JPG maps) --------------------
BASE="https://dl.polyhaven.org/file/ph-assets"
for f in \
  "Textures/jpg/2k/asphalt_06/asphalt_06_diff_2k.jpg" \
  "Textures/jpg/2k/asphalt_06/asphalt_06_nor_gl_2k.jpg" \
  "Textures/jpg/2k/asphalt_06/asphalt_06_arm_2k.jpg" \
  "Textures/jpg/2k/leafy_grass/leafy_grass_diff_2k.jpg" \
  "Textures/jpg/2k/leafy_grass/leafy_grass_nor_gl_2k.jpg" \
  "Textures/jpg/2k/leafy_grass/leafy_grass_arm_2k.jpg"; do
  curl -sL --fail -o "$DL/$(basename "$f")" "$BASE/$f"
done

# --- Poly Haven HDRI: Kloofendal 48d Partly Cloudy (Pure Sky, 2k HDR) ------
curl -sL --fail -o "$ROOT/assets/sky/kloofendal_48d_partly_cloudy_puresky_2k.hdr" \
  "$BASE/HDRIs/hdr/2k/kloofendal_48d_partly_cloudy_puresky_2k.hdr"

# --- Vazirmatn font (OFL 1.1) ----------------------------------------------
FONT_BASE="https://raw.githubusercontent.com/rastikerdar/vazirmatn/master/fonts/ttf"
for w in Regular Medium Bold Black; do
  curl -sL --fail -o "$ROOT/assets/fonts/Vazirmatn-$w.ttf" "$FONT_BASE/Vazirmatn-$w.ttf"
done
curl -sL --fail -o "$ROOT/assets/fonts/OFL.txt" \
  "https://raw.githubusercontent.com/rastikerdar/vazirmatn/master/OFL.txt"

echo "Downloaded. Next: python3 tools/prep_textures.py $DL"
