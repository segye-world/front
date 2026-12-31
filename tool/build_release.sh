#!/usr/bin/env bash
# Play Console 에 올릴 앱 번들(.aab)을 만듭니다.
#
#   API_BASE_URL=https://api.example.com KAKAO_NATIVE_APP_KEY=... tool/build_release.sh
#
# 업로드할 때마다 pubspec.yaml 의 version: x.y.z+N 에서 N 을 먼저 올려야 합니다.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() {
  echo "오류: $1" >&2
  exit 1
}

# 릴리즈 빌드는 http 통신이 막혀 있어 https 주소만 쓸 수 있습니다.
[[ "${API_BASE_URL:-}" == https://* ]] || fail "API_BASE_URL 에 https:// 로 시작하는 서버 주소를 넣어 주세요."
[[ -n "${KAKAO_NATIVE_APP_KEY:-}" ]] || fail "KAKAO_NATIVE_APP_KEY 에 카카오 네이티브 앱 키를 넣어 주세요."
[[ -f android/key.properties ]] || fail "android/key.properties 가 없습니다. android/key.properties.example 을 참고해 만들어 주세요."

echo "버전: $(sed -n 's/^version: *//p' pubspec.yaml)"

flutter build appbundle --release \
  --dart-define=API_BASE_URL="$API_BASE_URL" \
  --dart-define=KAKAO_NATIVE_APP_KEY="$KAKAO_NATIVE_APP_KEY"

echo "완료: build/app/outputs/bundle/release/app-release.aab"
