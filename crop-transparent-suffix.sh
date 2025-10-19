#!/usr/bin/env bash
set -euo pipefail

# 지정 디렉토리의 모든 PNG를 찾아,
# 알파 임계값 이상인 픽셀들의 연결요소를 분석하여
# 가장 큰 내용 영역의 바운딩 박스를 얻고,
# PAD(px) 패딩을 남기고 크롭하여 *_cropped.png 로 저장.
#
# 사용법:
#   ./crop-transparent-suffix.sh <디렉토리> [--pad 1] [--alpha-thr 5]
# 예:
#   ./crop-transparent-suffix.sh ./images --alpha-thr 8 --pad 0

has_cmd() { command -v "$1" >/dev/null 2>&1; }

IM=""
if has_cmd magick; then IM="magick"
elif has_cmd convert; then IM="convert"
else echo "Error: ImageMagick 필요 (brew install imagemagick)"; exit 1; fi

if [ $# -lt 1 ]; then
  echo "사용법: $0 <디렉토리> [--pad N] [--alpha-thr PERCENT]"
  exit 1
fi

ROOT="$1"; shift
[ -d "$ROOT" ] || { echo "Error: 디렉토리 아님 -> $ROOT"; exit 1; }

PAD=1           # 남길 테두리(px)
ALPHA_THR=5     # 알파 임계값(%): 0~100. 희미한 외곽 무시하려면 5~12 권장
while [ $# -gt 0 ]; do
  case "$1" in
    --pad) PAD="${2:-1}"; shift 2 ;;
    --alpha-thr) ALPHA_THR="${2:-5}"; shift 2 ;;
    *) echo "알 수 없는 옵션: $1"; exit 1 ;;
  esac
done

to_lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
is_png() { local b ext; b="$(basename "$1")"; ext="${b##*.}"; [ "$(to_lower "$ext")" = "png" ]; }
has_cropped_suffix() { local b; b="$(to_lower "$(basename "$1")")"; case "$b" in *_cropped.png) return 0;; *) return 1;; esac; }

# WxH+X+Y -> W,H,X,Y
parse_bbox() {
  # 입력: "WxH+X+Y"
  local g="$1"
  case "$g" in *x*+*+* ) : ;; *x* ) g="${g}+0+0" ;; * ) return 1 ;; esac
  W="${g%%x*}"; g="${g#*x}"
  H="${g%%+*}"; g="${g#*+}"
  X="${g%%+*}"; Y="${g#*+}"
}

process_file() {
  local src="$1"
  is_png "$src" || { echo "건너뜀(PNG 아님): $src"; return; }
  has_cropped_suffix "$src" && { echo "건너뜀(이미 _cropped): $src"; return; }

  local dir base stem dst; dir="$(dirname "$src")"; base="$(basename "$src")"
  stem="${base%.*}"; dst="${dir}/${stem}_cropped.png"

  # 원본 크기
  read IW IH <<EOF
$($IM "$src" -format "%w %h" info:)
EOF

  # 1) 알파 채널 추출 → 임계값으로 이분화(희미한 외곽 배경 처리)
  # 2) 4-연결요소 분석, verbose 로그에서 각 컴포넌트의 바운딩 박스/면적을 얻음
  #    첫 번째( id:0 )가 배경(전체 캔버스)인 경우가 많으므로,
  #    id>=1 중 "가장 큰 면적"의 bbox를 선택
  local log
  if has_cmd magick; then
    # IM7
    log="$(
      magick "$src" -alpha extract \
        -threshold "${ALPHA_THR}%" \
        -define connected-components:verbose=true \
        -connected-components 4 null: 2>&1
    )"
  else
    # IM6 (convert)
    log="$(
      convert "$src" -alpha extract \
        -threshold "${ALPHA_THR}%" \
        -define connected-components:verbose=true \
        -connected-components 4 null: 2>&1
    )"
  fi

  # 3) 로그에서 id>=1 컴포넌트의 "bounding-box"와 "area"를 파싱
  #    형식 예) "  1: 300x250+50+60  ...  75000"
  #    awk로 면적 최댓값의 bbox를 선택
  #    (macOS 기본 awk 호환)
  local best
  best="$(
    printf '%s\n' "$log" \
    | awk '
      BEGIN{bestA=0; best=""}
      # 라인 예: "  1: 300x250+50+60  ...  75000"
      /^[[:space:]]*[0-9]+:/{
        # id
        sub(/^[[:space:]]*/,""); split($0, a, ":");
        id=a[1]+0;
        if(id==0) next;     # 배경 컴포넌트 제외
        # bbox는 콜론 뒤 첫 토큰(공백 구분)
        b=$0; sub(/^[^:]*:[[:space:]]*/,"",b);
        split(b, t, /[[:space:]]+/);
        bbox=t[1];
        # area는 라인 끝의 숫자로 가정
        area=0;
        for(i=NF;i>=1;i--){
          if($i ~ /^[0-9]+$/){ area=$i; break; }
        }
        if(area>bestA){ bestA=area; best=bbox; }
      }
      END{ if(bestA>0) print best; }
    '
  )"

  # 예외 처리: 내용 없음(전부 투명)이거나 파싱 실패 → 원본 복사
  if [ -z "${best:-}" ]; then
    echo "경고: 내용 BBox 탐지 실패(전부 투명/불투명 가능) → 원본 복사: $src"
    cp -f "$src" "$dst"; return
  fi

  local W H X Y NX NY NW NH
  parse_bbox "$best" || { echo "bbox 파싱 실패: $best → 원본 복사"; cp -f "$src" "$dst"; return; }

  # PAD 적용 + 경계 클램프
  NX=$(( X > PAD ? X - PAD : 0 ))
  NY=$(( Y > PAD ? Y - PAD : 0 ))
  NW=$(( W + 2 * PAD ))
  NH=$(( H + 2 * PAD ))
  [ $((NX + NW)) -gt "$IW" ] && NW=$(( IW - NX ))
  [ $((NY + NH)) -gt "$IH" ] && NH=$(( IH - NY ))

  # 최종 크롭
  $IM "$src" -crop "${NW}x${NH}+${NX}+${NY}" +repage "PNG32:${dst}"
  echo "생성: $dst  (thr=${ALPHA_THR}%, pad=${PAD}px, bbox=${W}x${H}+${X}+${Y})"
}

# 재귀 처리
find "$ROOT" -type f -iname "*.png" -print0 | while IFS= read -r -d '' f; do
  process_file "$f"
done

echo "완료."
