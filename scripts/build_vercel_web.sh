#!/usr/bin/env bash
set +x
set -euo pipefail
umask 077

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
cd "$repo_root"

if (( $# > 1 )); then
  printf '%s\n' 'Uso: bash scripts/build_vercel_web.sh [directorio de preparación vacío]' >&2
  exit 2
fi

stage=
if (( $# == 1 )); then
  stage=$(cd "$1" && pwd -P)
  if git -C "$stage" rev-parse --is-inside-work-tree >/dev/null 2>&1 ||
     [[ -n $(find "$stage" -mindepth 1 -maxdepth 1 -print -quit) ]]; then
    printf '%s\n' 'Usa un directorio vacío fuera de un repositorio Git para el artefacto.' >&2
    exit 2
  fi
fi

defines=$(mktemp --suffix=.json)
trap 'unlink -- "$defines"' EXIT

node - "$defines" <<'JS'
const { writeFileSync } = require('node:fs');

function fail(message) {
  console.error(message);
  process.exit(2);
}

let url;
try {
  url = new URL(process.env.SUPABASE_URL);
} catch {
  fail('Configura SUPABASE_URL con el origen HTTPS del proyecto Supabase.');
}
if (url.protocol !== 'https:' || !/^[a-z0-9]+\.supabase\.co$/.test(url.hostname) ||
    url.port || url.username || url.password || url.pathname !== '/' ||
    url.search || url.hash) {
  fail('SUPABASE_URL debe ser la URL HTTPS base de un proyecto Supabase.');
}

const key = process.env.SUPABASE_PUBLISHABLE_KEY || '';
if (!/^sb_publishable_[\w-]+$/.test(key)) {
  try {
    const [header, payload, signature, extra] = key.split('.');
    if (!header || !payload || !signature || extra !== undefined) throw new Error();
    const claims = JSON.parse(Buffer.from(payload, 'base64url'));
    if (claims.role !== 'anon' || claims.ref !== url.hostname.split('.')[0]) throw new Error();
  } catch {
    fail('Usa una clave publicable de Supabase o la clave anon del mismo proyecto.');
  }
}

writeFileSync(process.argv[2], JSON.stringify({
  SUPABASE_URL: url.origin,
  SUPABASE_PUBLISHABLE_KEY: key,
}));
JS

version=$(tr -d '\r\n' < .flutter-version)
flutter_bin=${FLUTTER_BIN:-$(command -v flutter || true)}
if [[ -z $flutter_bin ]]; then
  sdk="$repo_root/.dart_tool/vercel-flutter-$version"
  if [[ ! -x "$sdk/bin/flutter" ]]; then
    mkdir -p -- "$repo_root/.dart_tool"
    git clone --depth 1 --branch "$version" https://github.com/flutter/flutter.git "$sdk"
  fi
  flutter_bin="$sdk/bin/flutter"
fi

"$flutter_bin" --version --machine | node -e '
  const sdk = JSON.parse(require("node:fs").readFileSync(0));
  if (sdk.frameworkVersion !== process.argv[1]) {
    console.error("La versión del SDK debe coincidir con .flutter-version.");
    process.exit(2);
  }
' "$version"

"$flutter_bin" pub get --enforce-lockfile
"$flutter_bin" build web --no-pub --base-href / --dart-define-from-file="$defines"
for asset in index.html flutter_bootstrap.js main.dart.js; do
  test -s "build/web/$asset"
done

node - "$defines" "$stage" <<'JS'
const { cpSync, existsSync, mkdirSync, readdirSync, readFileSync, unlinkSync, writeFileSync } = require('node:fs');
const { join } = require('node:path');
const [defines, stage] = process.argv.slice(2);
const injected = JSON.parse(readFileSync(defines));
const bundle = readFileSync('build/web/main.dart.js');
if (Object.values(injected).some(value => !bundle.includes(value))) {
  console.error('No se pudo comprobar la configuración pública en el artefacto compilado.');
  process.exit(2);
}

// Flutter genera este marcador para su directorio local de compilación.
const buildId = 'build/web/.last_build_id';
if (existsSync(buildId)) unlinkSync(buildId);
const files = readdirSync('build/web', { recursive: true, withFileTypes: true });
if (files.some(file => file.isSymbolicLink() || /^(?:\.|.*\.(?:pdf|local\.json)$)/i.test(file.name))) {
  console.error('El artefacto contiene un enlace o archivo privado.');
  process.exit(2);
}

if (stage) {
  const output = join(stage, '.vercel', 'output');
  const { routes } = JSON.parse(readFileSync('vercel.json'));
  mkdirSync(output, { recursive: true });
  cpSync('build/web', join(output, 'static'), { recursive: true });
  writeFileSync(join(output, 'config.json'), JSON.stringify({ version: 3, routes }, null, 2) + '\n');
}
JS
