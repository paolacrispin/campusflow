#!/usr/bin/env bash
set -euo pipefail
command -v flutter >/dev/null || { echo 'Instala Flutter SDK y agrégalo al PATH'; exit 1; }
flutter create --platforms=web --project-name dabe_student_planner .
flutter pub get
flutter analyze
flutter test
echo 'Starter listo. Para abrir: flutter run -d chrome'
