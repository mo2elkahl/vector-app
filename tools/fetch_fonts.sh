#!/usr/bin/env bash
# Fetch the OFL fonts bundled by the Vector app from the official
# google/fonts repository (https://github.com/google/fonts).
#
# The font FILES are not committed to this repo (they are binary, ~8 MB);
# they are downloaded at build time — by this script in CI and locally
# whenever assets/fonts/ is empty. All of them are SIL OFL licensed.
#
# Usage: bash tools/fetch_fonts.sh
# Exits non-zero if any font fails to download or is not a valid TTF/OTF.

set -euo pipefail

BASE="https://raw.githubusercontent.com/google/fonts/main/ofl"
OUT="assets/fonts"
mkdir -p "$OUT"

# Format: "<remote path under ofl/>|<local filename>"
FONTS=(
  "almarai/Almarai-Light.ttf|Almarai-Light.ttf"
  "almarai/Almarai-Regular.ttf|Almarai-Regular.ttf"
  "almarai/Almarai-Bold.ttf|Almarai-Bold.ttf"
  "almarai/Almarai-ExtraBold.ttf|Almarai-ExtraBold.ttf"
  "amiri/Amiri-Regular.ttf|Amiri-Regular.ttf"
  "amiri/Amiri-Bold.ttf|Amiri-Bold.ttf"
  "amiri/Amiri-Italic.ttf|Amiri-Italic.ttf"
  "amiri/Amiri-BoldItalic.ttf|Amiri-BoldItalic.ttf"
  "arefruqaa/ArefRuqaa-Regular.ttf|ArefRuqaa-Regular.ttf"
  "arefruqaa/ArefRuqaa-Bold.ttf|ArefRuqaa-Bold.ttf"
  "cairo/Cairo[slnt,wght].ttf|Cairo[slnt,wght].ttf"
  "tajawal/Tajawal-Regular.ttf|Tajawal-Regular.ttf"
  "tajawal/Tajawal-Medium.ttf|Tajawal-Medium.ttf"
  "tajawal/Tajawal-Bold.ttf|Tajawal-Bold.ttf"
  "tajawal/Tajawal-ExtraBold.ttf|Tajawal-ExtraBold.ttf"
  "notonaskharabic/NotoNaskhArabic[wght].ttf|NotoNaskhArabic[wght].ttf"
  "scheherazadenew/ScheherazadeNew-Regular.ttf|ScheherazadeNew-Regular.ttf"
  "scheherazadenew/ScheherazadeNew-Medium.ttf|ScheherazadeNew-Medium.ttf"
  "scheherazadenew/ScheherazadeNew-SemiBold.ttf|ScheherazadeNew-SemiBold.ttf"
  "scheherazadenew/ScheherazadeNew-Bold.ttf|ScheherazadeNew-Bold.ttf"
  "reemkufi/ReemKufi[wght].ttf|ReemKufi[wght].ttf"
  "rakkas/Rakkas-Regular.ttf|Rakkas-Regular.ttf"
  "lalezar/Lalezar-Regular.ttf|Lalezar-Regular.ttf"
  "markazitext/MarkaziText[wght].ttf|MarkaziText[wght].ttf"
  "elmessiri/ElMessiri[wght].ttf|ElMessiri[wght].ttf"
  "changa/Changa[wght].ttf|Changa[wght].ttf"
  "mada/Mada[wght].ttf|Mada[wght].ttf"
  "harmattan/Harmattan-Regular.ttf|Harmattan-Regular.ttf"
  "harmattan/Harmattan-Bold.ttf|Harmattan-Bold.ttf"
  "lateef/Lateef-Regular.ttf|Lateef-Regular.ttf"
)

# URL-encode [ ] and , in the remote path (variable-font filenames).
urlencode() {
  local s="$1"
  s="${s//\[/%5B}"; s="${s//\]/%5D}"; s="${s//,/%2C}"
  printf '%s' "$s"
}

downloaded=0
for entry in "${FONTS[@]}"; do
  remote="${entry%%|*}"
  local_name="${entry##*|}"
  dest="$OUT/$local_name"
  if [ -s "$dest" ]; then
    echo "exists: $local_name"
  else
    url="$BASE/$(urlencode "$remote")"
    echo "fetch: $local_name"
    curl -fL --retry 3 -o "$dest" "$url"
  fi
  # Validate: TTF magic 00 01 00 00, OTF magic "OTTO", or "true".
  magic="$(od -An -tx1 -N 4 "$dest" | tr -d ' \n')"
  case "$magic" in
    00010000|4f54544f|74727565) ;;
    *) echo "ERROR: $local_name is not a valid font (magic $magic)"; exit 1 ;;
  esac
  downloaded=$((downloaded + 1))
done

count="$(ls -1 "$OUT" | wc -l)"
echo "OK: $downloaded fonts verified in $OUT (total $count files)"
