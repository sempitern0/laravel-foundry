#!/usr/bin/env sh
# Application checks for a generated app/ (`make app-check`, .github/workflows/application.yml).
# Runs INSIDE the composer tooling container, which has the same PHP version and extensions as
# the PHP-FPM runtime, so a lockfile that needs another PHP fails here and not at release time.
# Optional tools run only when the project installed them; nothing is assumed about the starter.
#   --install   reproducible install from the lockfiles first (CI, or a fresh checkout)
set -eu
cd /var/www/html
install=0
[ "${1:-}" != --install ] || install=1

step() { printf '\n== %s\n' "$1"; }
skip() { printf '   (skipped: %s)\n' "$1"; }
has_script() { php -r 'exit(isset(json_decode(file_get_contents($argv[1]), true)["scripts"][$argv[2]]) ? 0 : 1);' "$1" "$2"; }

[ -f artisan ] || { echo 'app-check: no Laravel application in app/ yet (run make setup).' >&2; exit 1; }
[ -f composer.lock ] || { echo 'app-check: app/composer.lock is missing; version it for reproducible installs.' >&2; exit 1; }

step 'PHP platform of composer.lock against the runtime image'
php -v | head -n 1
composer check-platform-reqs --lock --no-interaction

if [ "$install" = 1 ]; then
  step 'Install locked PHP dependencies'
  composer install --no-interaction --prefer-dist --no-progress
fi

if [ -f package.json ]; then
  if [ "$install" = 1 ]; then
    step 'Install locked JavaScript dependencies'
    [ -f package-lock.json ] || { echo 'app-check: app/package-lock.json is missing.' >&2; exit 1; }
    sh /opt/letsgo/npm-ensure.sh  # npm ci into the shared volume, skipped when the lock is installed
  fi
  step 'Build assets'
  if has_script package.json build; then npm run build; else skip 'no "build" script'; fi
fi

if [ ! -f .env ]; then
  step 'Disposable application environment'
  cp .env.example .env
  php artisan key:generate --ansi
fi

step 'Formatting (Pint)'
if [ -x vendor/bin/pint ]; then vendor/bin/pint --test; else skip 'laravel/pint is not installed'; fi

step 'Static analysis'
if has_script composer.json types:check; then composer types:check
elif [ -x vendor/bin/phpstan ] && { [ -f phpstan.neon ] || [ -f phpstan.neon.dist ]; }; then vendor/bin/phpstan analyse --no-progress
else skip 'no "types:check" script nor PHPStan configuration'
fi

step 'Tests'
# Same isolation as `make test`: never read a cached local configuration.
APP_ENV=testing APP_CONFIG_CACHE=cache/config.testing.php php artisan test

printf '\n[OK] Application checks passed.\n'
