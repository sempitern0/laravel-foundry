#!/usr/bin/env sh
# Every environment template starts with "# <file> — <purpose>", and `make env-list` reports which
# real files exist without ever printing their values.
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
for template in "$root"/.env.example "$root"/*.env.example; do
  name=$(basename "${template%.example}")
  head -n 1 "$template" | grep -q "^# $(printf '%s' "$name" | sed 's/[.]/[.]/g') — ." \
    || { echo "Missing '# $name — purpose' header in $template" >&2; exit 1; }
done
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT HUP INT TERM
mkdir -p "$temp/scripts" "$temp/app"
cp "$root/scripts/env-list.sh" "$temp/scripts/"
cp "$root"/.env.example "$root"/*.env.example "$temp/"
printf 'APP_NAME=Example\n' > "$temp/app/.env.example"
printf 'APP_KEY=base64:do-not-print\n' > "$temp/app.production.env"
out=$(sh "$temp/scripts/env-list.sh")
printf '%s\n' "$out"
printf '%s\n' "$out" | grep -q '^app.production.env *present *Laravel settings of one staging'
printf '%s\n' "$out" | grep -q '^\.env *missing *Docker/Compose settings'
printf '%s\n' "$out" | grep -q '^app/.env *missing *Laravel application settings'
if printf '%s\n' "$out" | grep -q 'do-not-print'; then echo 'env-list printed a value' >&2; exit 1; fi
echo 'PASS env templates have headers and env-list reports files without values'
