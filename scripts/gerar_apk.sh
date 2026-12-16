#!/usr/bin/env bash
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_DIR"

if ! command -v flutter >/dev/null 2>&1; then
  echo "ERRO: Flutter não foi encontrado no PATH. Confira a instalação do Flutter."
  exit 1
fi
if [[ ! -f "android/app/src/main/AndroidManifest.xml" ]]; then
  echo "ERRO: pasta Android não encontrada. Execute 'flutter create --platforms=android .' na raiz do projeto e tente novamente."
  exit 1
fi

bash scripts/configurar_android.sh
flutter clean
flutter pub get
# Auth is opt-in at build time. A malformed or borrowed client ID must
# fail the release rather than accidentally enable another Miau app.
auth_args=()
if [[ "${MIAU_OAUTH_ENABLED:-false}" == "true" ]]; then
  client_id="${MIAU_OAUTH_CLIENT_ID:-}"
  if [[ ! "$client_id" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ || "${client_id,,}" == "47128ba6-85fd-4eae-b1b3-fba54ce7138a" ]]; then
    echo "ERRO: configure um cliente OAuth público exclusivo do Miau Remédios."
    exit 1
  fi
  auth_args+=("--dart-define=MIAU_OAUTH_ENABLED=true" "--dart-define=MIAU_OAUTH_CLIENT_ID=$client_id")
fi
if [[ "${MIAU_PASSWORD_RECOVERY_CODE:-false}" == "true" ]]; then
  auth_args+=("--dart-define=MIAU_PASSWORD_RECOVERY_CODE=true")
fi
flutter build apk --release "${auth_args[@]}"

SOURCE="build/app/outputs/flutter-apk/app-release.apk"
VERSION="$(sed -nE 's/^version: ([0-9]+\.[0-9]+\.[0-9]+)\+.*/\1/p' pubspec.yaml)"
if [[ -z "$VERSION" ]]; then
  echo "ERRO: não foi possível identificar a versão em pubspec.yaml"
  exit 1
fi
TARGET="build/app/outputs/flutter-apk/miau-remedios-${VERSION}.apk"
if [[ ! -f "$SOURCE" ]]; then
  echo "ERRO: build terminou sem gerar o APK esperado: $SOURCE"
  exit 1
fi
cp "$SOURCE" "$TARGET"
echo
echo "APK gerado com sucesso: $TARGET"
