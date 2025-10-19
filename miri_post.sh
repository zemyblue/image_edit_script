#!/usr/bin/env bash
# miri_post.sh — MiriCanvas Hub 업로드용 후처리 & 폴더정리 (macOS 우선)
# 사용법: ./miri_post.sh <INCOMING_DIR> [OUT_ROOT]
# 예시:   ./miri_post.sh ./incoming ./assets

set -euo pipefail

# =========[ 사용자 설정 ]=========
MAX_PX="${MAX_PX:-3800}"          # 긴 변 최대 px
JPG_QUALITY="${JPG_QUALITY:-82}"  # JPG 품질(권장 80~85)
PNG_MINQ="${PNG_MINQ:-70}"        # pngquant 최소 품질
PNG_MAXQ="${PNG_MAXQ:-90}"        # pngquant 최대 품질
DPI="${DPI:-120}"                 # 출력 dpi
# =================================

INCOMING="${1:-}"
OUTROOT="${2:-./dist}"

if [[ -z "${INCOMING}" ]]; then
  echo "❗️INCOMING 디렉토리를 지정하세요."
  echo "   예) ./miri_post.sh ./incoming ./assets"
  exit 1
fi

# macOS 기본: Homebrew 경로도 PATH에 추가
export PATH="/opt/homebrew/bin:/usr/local/bin:${PATH}"

# =============[ 함수 ]==============
need() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "⚠️  '$1'가 없습니다."
    MISSING=1
  fi
}

install_help() {
  if [[ "${OSTYPE}" == "darwin"* ]]; then
    cat <<'EOS'
macOS 설치 팁:
  brew install imagemagick pngquant
  npm i -g svgo
EOS
  else
    cat <<'EOS'
Linux(Ubuntu) 설치 팁:
  sudo apt-get update
  sudo apt-get install -y imagemagick pngquant
  npm i -g svgo
EOS
  fi
}

ensure_deps() {
  MISSING=0
  need mogrify     # ImageMagick
  need identify    # ImageMagick
  need convert     # ImageMagick
  need pngquant
  need svgo
  if [[ "${MISSING}" -eq 1 ]]; then
    echo "❗️필수 도구가 누락됨. 아래를 참고해 설치하세요:"
    install_help
    exit 2
  fi
}

mk_tree() {
  mkdir -p "${OUTROOT}"/{backgrounds,objects,icons,patterns,motifs,others,logs,tmp}
}

# 공백/한글/대문자 등 파일명을 업로드 친화적으로 정리
sanitize_name() {
  local base="$1"
  # 소문자, 공백→_, 연속 _ 정리, 한글/일부 특수문자 허용
  local name
  name="$(echo "$base" \
    | tr '[:upper:]' '[:lower:]' \
    | sed -E 's/[[:space:]]+/_/g; s/[_-]+/_/g; s/[^a-z0-9._가-힣-]/_/g')"
  echo "${name}"
}

# ImageMagick 기반 JPG 표준화
process_jpg() {
  local src="$1" dst="$2"
  # 긴 변 기준 축소, sRGB, 120dpi, 메타 스트립
  mogrify \
    -resize "${MAX_PX}x${MAX_PX}>" \
    -filter Lanczos \
    -strip \
    -colorspace sRGB \
    -interlace Plane \
    -quality "${JPG_QUALITY}" \
    -define jpeg:dct-method=float \
    -units PixelsPerInch -density "${DPI}" \
    "$src"
  mv "$src" "$dst"
}

# PNG 투명자산 최적화
process_png() {
  local src="$1" dst="$2"
  # 긴 변 축소(필요 시), 색공간 정리 후 pngquant
  mogrify \
    -resize "${MAX_PX}x${MAX_PX}>" \
    -strip \
    -colorspace sRGB \
    -units PixelsPerInch -density "${DPI}" \
    "$src"
  pngquant --strip --quality="${PNG_MINQ}-${PNG_MAXQ}" --ext .png --force "$src" || true
  mv "$src" "$dst"
}

# SVG 최적화
process_svg() {
  local src="$1" dst="$2"
  svgo --multipass "$src" -o "$src".opt.svg >/dev/null 2>&1 || svgo "$src" -o "$src".opt.svg
  mv "$src".opt.svg "$dst"
}

route_and_process() {
  local f="$1"
  local base="$(basename "$f")"
  local clean="$(sanitize_name "$base")"
  local ext="${clean##*.}"
  local tmp="${OUTROOT}/tmp/${clean}"

  # 작업 디렉토리로 복사(이름 정리)
  cp "$f" "$tmp"

  case "${ext}" in
    jpg|jpeg|JPG|JPEG)
      # 카테고리 추정: pattern/motif 키워드 라우팅
      shopt -s nocasematch
      if [[ "$clean" =~ pattern|tile ]]; then
        process_jpg "$tmp" "${OUTROOT}/patterns/$clean"
      elif [[ "$clean" =~ motif|11|promo ]]; then
        process_jpg "$tmp" "${OUTROOT}/motifs/$clean"
      else
        process_jpg "$tmp" "${OUTROOT}/backgrounds/$clean"
      fi
      shopt -u nocasematch
      ;;
    png|PNG)
      # 오브젝트/패턴 라우팅
      shopt -s nocasematch
      if [[ "$clean" =~ pattern|tile ]]; then
        process_png "$tmp" "${OUTROOT}/patterns/$clean"
      else
        process_png "$tmp" "${OUTROOT}/objects/$clean"
      fi
      shopt -u nocasematch
      ;;
    svg|SVG)
      process_svg "$tmp" "${OUTROOT}/icons/$clean"
      ;;
    *)
      mv "$tmp" "${OUTROOT}/others/$clean"
      ;;
  esac
}

summary() {
  echo "✅ 완료!"
  echo " - Backgrounds : $(find "${OUTROOT}/backgrounds" -type f | wc -l | tr -d ' ')"
  echo " - Objects     : $(find "${OUTROOT}/objects"     -type f | wc -l | tr -d ' ')"
  echo " - Icons(SVG)  : $(find "${OUTROOT}/icons"       -type f | wc -l | tr -d ' ')"
  echo " - Patterns    : $(find "${OUTROOT}/patterns"    -type f | wc -l | tr -d ' ')"
  echo " - Motifs      : $(find "${OUTROOT}/motifs"      -type f | wc -l | tr -d ' ')"
  echo " - Others      : $(find "${OUTROOT}/others"      -type f | wc -l | tr -d ' ')"
  echo "출력 경로: ${OUTROOT}"
}

# =============[ 메인 ]==============
ensure_deps
mk_tree

# INCOMING 전체 순회
shopt -s nullglob
FILES=()
while IFS= read -r file; do
  FILES+=("$file")
done < <(find "$INCOMING" -type f \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.svg" \))
if [[ "${#FILES[@]}" -eq 0 ]]; then
  echo "❗️처리할 이미지가 없습니다: $INCOMING"
  exit 0
fi

echo "➡️  총 ${#FILES[@]}개 파일 처리 시작…"
for f in "${FILES[@]}"; do
  route_and_process "$f"
done

summary
