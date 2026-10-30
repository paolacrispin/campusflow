$ErrorActionPreference = 'Stop'
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) { throw 'Instala Flutter SDK y agrégalo al PATH' }
flutter create --platforms=web --project-name dabe_student_planner .
if ($LASTEXITCODE -ne 0) { throw 'flutter create falló' }
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'flutter pub get falló' }
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'flutter analyze falló' }
flutter test
if ($LASTEXITCODE -ne 0) { throw 'flutter test falló' }
Write-Output 'Starter listo. Para abrir: flutter run -d chrome'
