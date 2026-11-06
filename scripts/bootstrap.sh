#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
command -v flutter >/dev/null || { echo 'Instala Flutter SDK (version en .flutter-version) y agregalo al PATH'; exit 1; }
expected="$(tr -d '\r\n' < .flutter-version)"
actual="$(flutter --version --machine | python3 -c 'import json,sys; print(json.load(sys.stdin)["frameworkVersion"])')"
[[ "$actual" == "$expected" ]] || { echo "Se requiere Flutter $expected; encontrado $actual"; exit 1; }
flutter pub get --enforce-lockfile
flutter analyze
flutter test
flutter build web
test -s build/web/index.html
test -s build/web/main.dart.js
test -s build/web/flutter_bootstrap.js
echo 'Arranque verificado. Para abrir: flutter run -d chrome'
