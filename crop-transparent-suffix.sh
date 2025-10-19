#!/usr/bin/env bash
set -euo pipefail

# 지정 디렉토리 내 모든 PNG를 재귀 탐색하여
# 투명(알파) 여백을 트리밍하고
# 원본 옆에 *_cropped.png 파일로 저장합니다.
#
# 사용법:
#   ./crop-transparent-suffix.sh <디렉토리경로>
#
# 예:
#   ./crop-transparent-suffix.sh ./images
#
# 동작:
#   - *_cropped.png 파일은 자동으로 건너뜀
#   - 알파 보존(PNG32), +repage로 가상 캔버스 초기화
#   - 경계 안정화를 위해 투명 테두리 1px 추가 후 -trim

has_cmd() { command -v "$1" >/dev/null 2>&1; }

IM=""
if has_cmd magick; then
  IM="magick"
elif has_cmd convert; then
  IM="convert"
else
  echo "Error: ImageMagick가 필요합니다. (macOS: brew install imagemagick)" >&2
  exit 1
fi

if [ $# -ne 1 ]; then
  echo "사용법: $0 <디렉토리경로>" >&2
  exit 1
fi

ROOT="$1"
if [ ! -d "$ROOT" ]; then
  echo "Error: 디렉토리가 아닙니다 -> $ROOT" >&2
  exit 1
fi

to_lower() {
  # POSIX 호환 소문자 변환
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]'
}

is_png() {
  # 확장자를 소문자로 만들어 png 여부 판별
  local f="$1"
  local base ext lc_ext
  base="$(basename "$f")"
  ext="${base##*.}"
  lc_ext="$(to_lower "$ext")"
  [ "$lc_ext" = "png" ]
}

has_cropped_suffix() {
  # 파일명이 *_cropped.png 인지(대소문자 무시)
  local f="$1"
  local base lc_base
  base="$(basename "$f")"
  lc_base="$(to_lower "$base")"
  case "$lc_base" in
    *_cropped.png) return 0 ;;
    *)             return 1 ;;
  esac
}

process_file() {
  local src="$1"

  # PNG 아니면 패스
  if ! is_png "$src"; then
    echo "건너뜀(PNG 아님): $src"
    return 0
  fi

  # 이미 _cropped면 패스
  if has_cropped_suffix "$src"; then
    echo "건너뜀(이미 _cropped): $src"
    return 0
  fi

  local dir base stem dst
  dir="$(dirname "$src")"
  base="$(basename "$src")"
  stem="${base%.*}"
  dst="${dir}/${stem}_cropped.png"

  # 크롭 수행
  # - 투명 테두리 1px 추가 → -trim → +repage → PNG32(알파 보존)
  $IM "$src" -alpha on -bordercolor none -border 1 -trim +repage "PNG32:${dst}"

  echo "생성: $dst"
}

# 재귀 탐색 (공백/한글 파일명 안전)
# BSD/macOS find도 동작하도록 -print0 사용
find "$ROOT" -type f -iname "*.png" -print0 | while IFS= read -r -d '' f; do
  process_file "$f"
done

echo "완료되었습니다."
