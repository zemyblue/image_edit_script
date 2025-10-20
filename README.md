# 이미지 투명 영역 자동 크롭 스크립트

이 저장소는 ImageMagick을 활용해 PNG 이미지의 불필요한 투명 영역을 자동으로 잘라내고 `_cropped` 접미사를 붙인 새 이미지를 생성하는 Bash 스크립트를 제공합니다.

## 기능 요약

- 디렉토리 내 PNG 파일을 재귀적으로 탐색
- `_cropped.png` 파일은 자동으로 건너뜀
- 알파 채널을 기반으로 가장 큰 연결요소를 찾아 해당 영역만 크롭
- 지정한 픽셀만큼 패딩을 남겨 여백 확보
- macOS(`zsh`)와 Linux(`bash`) 환경 모두에서 사용 가능

## 요구 사항

- [ImageMagick](https://imagemagick.org/index.php)
  - ImageMagick 7(`magick`) 또는 6(`convert`) 명령 중 하나가 PATH에 존재해야 합니다.
- POSIX 호환 셸 환경 (스크립트는 `bash`를 사용합니다.)

## 설치

```bash
# 저장소 클론
git clone https://example.com/image_edit_script.git
cd image_edit_script

# 스크립트 실행 권한 부여 (필요한 경우)
chmod +x crop-transparent-suffix.sh
```

## 사용 방법

```bash
# 기본 사용 예시
./crop-transparent-suffix.sh <이미지_루트_디렉토리>

# 알파 임계값과 패딩을 조절한 실행 (macOS zsh / Linux bash 동일)
./crop-transparent-suffix.sh ./samples --alpha-thr 8 --pad 2
```

### 주요 옵션

| 옵션 | 설명 | 기본값 |
| ---- | ---- | ------ |
| `--pad <px>` | 크롭된 영역에 남길 테두리(px) | `1` |
| `--alpha-thr <percent>` | 알파 채널 임계값(0~100) | `5` |

스크립트 실행 후 각 원본 파일과 같은 위치에 `<파일명>_cropped.png` 결과물이 생성됩니다. 전부 투명한 이미지이거나 연결요소 분석이 불가능한 경우에는 원본이 그대로 복사됩니다.

## 동작 확인

스크립트는 문서 기반 프로젝트이므로 별도의 자동화된 테스트가 존재하지 않습니다. 대신 아래와 같이 샘플 이미지를 준비한 뒤 결과 파일 생성 여부를 확인할 수 있습니다.

```bash
# 예시 - samples 폴더의 PNG 이미지들을 처리
./crop-transparent-suffix.sh ./samples
```

## 라이선스

이 프로젝트는 [Apache License 2.0](./LICENSE) 하에 배포됩니다.
