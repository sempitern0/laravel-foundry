# Application CI

Foundry's `ci.yml` checks the template. Once a project versions its generated `app/` with
`composer.lock` and `package-lock.json`, `.github/workflows/application.yml` checks the
application on every pull request. In the pristine template there is no `app/artisan`: its
`detect` job reports that and the other jobs are skipped, so the workflow stays green.

## What it checks (`make app-check`)

The same script runs locally and in CI, inside the `composer` tooling container. That container
has the same PHP version and extensions as the PHP-FPM runtime, so the checks see what production
will see:

1. `composer check-platform-reqs --lock`: a lockfile resolved on another PHP version (for example
   a developer's PHP 8.3 against the 8.4 image) fails here instead of at release time.
2. With `ARGS=--install` (CI): `composer install` and `npm ci` from the lockfiles.
3. `npm run build` when `package.json` has a `build` script.
4. A disposable `app/.env` from `.env.example` when none exists (an existing one is never touched).
5. Optional tools, only when the project installed them: `vendor/bin/pint --test`, then
   `composer types:check` or PHPStan with a `phpstan.neon(.dist)`.
6. `php artisan test` with the same isolation as `make test`.

```sh
make app-check                 # with the dependencies already installed by make setup
make app-check ARGS=--install  # fresh checkout, as CI does
```

Template CI (`application-recipe` job) generates a disposable `laravel/laravel` application,
expects `make app-check` to pass, adds a failing test and expects it to fail.

Starters differ: Livewire, React, Vue, Svelte or an API all go through the same steps; anything
else (ESLint, TypeScript, Vitest, Playwright, database integration services) belongs in the
project's own workflow or as extra steps in its copy of `application.yml`.

## Interface smoke test (optional)

A protected URL that redirects to the login page also answers HTTP 200, so a status code proves
little. The smoke test opens each configured page in Chrome through the real Nginx and checks:

- it did not redirect elsewhere and did not answer an HTTP error;
- the expected text (`expect`) or element (`selector`) is there;
- no horizontal overflow at 360 and 1280 px, no browser errors and no serious or critical axe
  findings, in light and dark mode with reduced motion.

Enable it by copying the example and adapting it to the project:

```sh
cp tests/ui-smoke.example.json tests/ui-smoke.json
```

Start with one public page. For pages behind the login, set `"auth": true` and a `login` block
with test credentials that the project's seeders create (`"seed": true` runs `db:seed`); never real
accounts. `axeIgnore` lists axe rule ids to skip while a known finding is being fixed.

The `ui-smoke` job runs `scripts/ui-smoke.sh`, which builds a throwaway copy of the stack with a
SQLite `app/.env` and runs `scripts/ui-smoke.cjs` with pinned `puppeteer-core` and `axe-core`.
It refuses to run outside CI because it replaces `app/.env`. Template CI runs it on the skeleton's
welcome page and checks that a missing expected text fails.

## Candidate, not enabled: Docker layer cache for the PHP images

Multisuite measured a GitHub Actions layer cache (PR #52). Its one-off service change cut that
project's application job from 5 min 53 s to 3 min 57 s, but that saving came from the service,
not from caching. For the PHP build cache, the cold first run took the Linux infrastructure job
from 2 min 57 s to 4 min 25 s. Foundry keeps building `app`, `composer` and `node` without a cache.
Before enabling one, compare in this repository a cold run, several warm runs and a run after a
Dockerfile change, with the same smoke tests, and adopt it only if the usual runs save more than
exporting and loading the cache costs.
