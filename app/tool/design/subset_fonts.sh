#!/usr/bin/env bash
# Shrinks the bundled TTFs in place (app size): drops hinting (Flutter does not use it) and, for the Latin UI
# fonts, glyphs outside the scripts the app's languages use (Latin + extensions incl. Vietnamese, Cyrillic incl.
# Kazakh/Kyrgyz, Greek, punctuation, currency incl. U+20BC manat, arrows, math, symbols). Missing glyphs fall
# back to the system font. Arabic fonts keep every glyph. Idempotent. Needs fontTools (pip install fonttools).
# Usage: bash app/tool/design/subset_fonts.sh   (from the repo root or app/)
set -euo pipefail
cd "$(dirname "$0")/../.."   # -> app/
F=assets/fonts
U="U+0000-024F,U+0250-02FF,U+0300-036F,U+0370-03FF,U+0400-052F,U+1C80-1C8F,U+1E00-1EFF,U+2000-206F,U+20A0-20CF,U+2100-214F,U+2190-21FF,U+2200-22FF,U+2460-24FF,U+25A0-25FF,U+2600-26FF,U+2700-27BF,U+FB00-FB06,U+FEFF,U+FFFD"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
sub() { # $1 file, $2 unicodes
  pyftsubset "$1" --unicodes="$2" --layout-features='*' --no-hinting --desubroutinize --name-IDs='*' \
    --name-languages='*' --notdef-outline --output-file="$TMP/out.ttf"
  mv "$TMP/out.ttf" "$1"
}
for f in "$F"/inter/*.ttf "$F"/nunito/*.ttf "$F"/plus_jakarta_sans/*.ttf "$F"/recap/PlusJakarta*.ttf \
         "$F"/recap/Switzer*.ttf "$F"/recap/NotoSans-*.ttf; do
  sub "$f" "$U"
done
for f in "$F"/noto_sans_arabic/*.ttf "$F"/recap/NotoNaskh*.ttf; do
  sub "$f" '*'
done
du -sh "$F"
