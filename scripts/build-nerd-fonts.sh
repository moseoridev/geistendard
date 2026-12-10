#!/usr/bin/env bash
set -euo pipefail

NERD_FONTS_VERSION="${NERD_FONTS_VERSION:-3.4.0}"
FONTFORGE_BIN="${FONTFORGE_BIN:-fontforge}"
SOURCE_DIR="${SOURCE_DIR:-fonts/ttf}"
OUTPUT_DIR="${OUTPUT_DIR:-fonts/nerd-font}"
project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

for command in "$FONTFORGE_BIN" curl unzip uv; do
  if ! command -v "$command" >/dev/null 2>&1; then
    echo "Required command not found: $command" >&2
    exit 1
  fi
done

shopt -s nullglob
source_fonts=("$SOURCE_DIR"/*.ttf)
if (( ${#source_fonts[@]} == 0 )); then
  echo "No source TTF fonts found in $SOURCE_DIR" >&2
  exit 1
fi

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

patcher_url="https://github.com/ryanoasis/nerd-fonts/releases/download/v${NERD_FONTS_VERSION}/FontPatcher.zip"
echo "Downloading Nerd Fonts patcher v${NERD_FONTS_VERSION}..."
curl --fail --location --retry 3 "$patcher_url" --output "$tmp_dir/FontPatcher.zip"
unzip -q "$tmp_dir/FontPatcher.zip" -d "$tmp_dir/patcher"

mkdir -p "$tmp_dir/fonts" "$OUTPUT_DIR"

for source_font in "${source_fonts[@]}"; do
  echo "Patching $source_font..."
  "$FONTFORGE_BIN" -script "$tmp_dir/patcher/font-patcher" \
    --complete \
    --single-width-glyphs \
    --careful \
    --quiet \
    --no-progressbars \
    --outputdir "$tmp_dir/fonts" \
    "$source_font"
done

patched_fonts=("$tmp_dir/fonts"/*.ttf)
if (( ${#patched_fonts[@]} != ${#source_fonts[@]} )); then
  echo "Expected ${#source_fonts[@]} patched fonts, found ${#patched_fonts[@]}" >&2
  exit 1
fi

uv run --project "$project_dir" python - "${patched_fonts[@]}" <<'PY'
import sys

from fontTools.ttLib import TTFont

from geistendard.builder import enforce_monospace_flags

for path in sys.argv[1:]:
    with TTFont(path, recalcTimestamp=False) as font:
        enforce_monospace_flags(font)
        font.save(path)
PY

mv -f "${patched_fonts[@]}" "$OUTPUT_DIR/"
echo "Nerd Font builds written to $OUTPUT_DIR"
