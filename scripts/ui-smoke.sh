#!/usr/bin/env sh
# Interface smoke test on a disposable copy of the stack (CI only; docs/APPLICATION_CI.md).
# Installs the locked dependencies, builds assets, prepares a throwaway SQLite app/.env, starts
# app + web through the real Nginx and runs scripts/ui-smoke.cjs with the given configuration.
#   sh scripts/ui-smoke.sh [tests/ui-smoke.json]
set -eu
cd "$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
if [ -f scripts/compose-files.sh ]; then . ./scripts/compose-files.sh; fi
config=${1:-tests/ui-smoke.json}
[ -f "$config" ] || { echo "ui-smoke: missing $config (start from tests/ui-smoke.example.json)." >&2; exit 1; }
# It writes app/.env and the SQLite database: never on a developer's working copy.
[ "${CI:-}" = true ] || { echo 'ui-smoke: runs only in CI (CI=true); it replaces app/.env.' >&2; exit 1; }
port=${HTTP_PORT:-8080}
seed=$(node -e 'process.stdout.write(JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")).seed ? "1" : "0")' "$config")

docker compose run --rm --no-deps -e SEED="$seed" composer sh -ec '
  composer install --no-interaction --prefer-dist --no-progress
  if [ -f package.json ]; then sh /opt/letsgo/npm-ensure.sh; if node -e "process.exit(require(\"./package.json\").scripts?.build ? 0 : 1)"; then npm run build; fi; fi
  [ -f .env ] || cp .env.example .env
  sed -i "/^DB_CONNECTION=/d;/^DB_DATABASE=/d" .env  # dotenv keeps the first value: replace, do not append
  printf "\nDB_CONNECTION=sqlite\nDB_DATABASE=/var/www/html/database/ui-smoke.sqlite\n" >> .env
  : > database/ui-smoke.sqlite
  php artisan key:generate --force --ansi
  php artisan migrate --force
  if [ "$SEED" = 1 ]; then php artisan db:seed --force; fi
'
docker compose up -d app web
for attempt in $(seq 1 60); do
  code=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$port/up" || true)
  [ "$code" = 200 ] && break
  sleep 1
done
[ "$code" = 200 ] || { docker compose logs --tail=80 app web; echo "ui-smoke: /up answered $code" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp scripts/ui-smoke.cjs "$config" "$work/"
(cd "$work" && npm install --no-audit --no-fund --no-save puppeteer-core@24.12.1 axe-core@4.10.3 >/dev/null)
node "$work/ui-smoke.cjs" "$work/$(basename "$config")" "http://127.0.0.1:$port" || { docker compose logs --tail=60 app web; exit 1; }
