#!/usr/bin/env bash
# Release build of the ShikkhaAI app against the real backend.
# USE_MOCK_API defaults to true in lib/core/config/env.dart, so a release build MUST pass false —
# this script always does, and refuses a localhost/emulator API URL.
#
#   API_BASE_URL=https://shikkha.example.com/api/v1 scripts/build-release.sh [appbundle|apk|ios]
#
# Android signing: android/key.properties (see android/key.properties.example). Without it the
# build is signed with the debug key and cannot be uploaded to Play.
set -euo pipefail
cd "$(dirname "$0")/.."

TARGET=${1:-appbundle}
API_BASE_URL=${API_BASE_URL:?set API_BASE_URL, e.g. https://shikkha.example.com/api/v1}
APP_NAME=${APP_NAME:-ShikkhaAI}

case "$API_BASE_URL" in
  https://*) ;;
  *) echo "API_BASE_URL must be an https:// URL for a release build (got $API_BASE_URL)" >&2; exit 1 ;;
esac
if [[ "$TARGET" != ios && ! -f android/key.properties ]]; then
  echo "warning: android/key.properties is missing; the build will use the DEBUG key" >&2
fi

DEFINES=(
  --dart-define=USE_MOCK_API=false
  --dart-define=API_BASE_URL="$API_BASE_URL"
  --dart-define=APP_NAME="$APP_NAME"
)

flutter pub get
case "$TARGET" in
  appbundle) flutter build appbundle --release "${DEFINES[@]}" ;;
  apk) flutter build apk --release --split-per-abi "${DEFINES[@]}" ;;
  ios) flutter build ipa --release "${DEFINES[@]}" ;;
  *) echo "unknown target $TARGET (appbundle|apk|ios)" >&2; exit 2 ;;
esac
echo "Built $TARGET with API_BASE_URL=$API_BASE_URL (USE_MOCK_API=false)"
