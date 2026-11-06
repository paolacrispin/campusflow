$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..')
try {
    if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) { throw 'Instala Flutter SDK (version en .flutter-version) y agregalo al PATH' }
    $expected = (Get-Content '.flutter-version' -Raw).Trim()
    $versionJson = flutter --version --machine
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo consultar Flutter' }
    $actual = ($versionJson | ConvertFrom-Json).frameworkVersion
    if ($actual -ne $expected) { throw "Se requiere Flutter $expected; encontrado $actual" }
    flutter pub get --enforce-lockfile
    if ($LASTEXITCODE -ne 0) { throw 'flutter pub get fallo' }
    flutter analyze
    if ($LASTEXITCODE -ne 0) { throw 'flutter analyze fallo' }
    flutter test
    if ($LASTEXITCODE -ne 0) { throw 'flutter test fallo' }
    flutter build web
    if ($LASTEXITCODE -ne 0) { throw 'flutter build web fallo' }
    foreach ($file in @('index.html', 'main.dart.js', 'flutter_bootstrap.js')) {
        $artifact = Join-Path 'build/web' $file
        if (-not (Test-Path $artifact) -or (Get-Item $artifact).Length -eq 0) { throw "Falta artefacto web: $file" }
    }
    Write-Output 'Arranque verificado. Para abrir: flutter run -d chrome'
} finally {
    Pop-Location
}
