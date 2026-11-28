#!/usr/bin/env sh
# compose.d/ extensions with their own profile, with a real engine (CI): `make down` removes their
# containers and `make reset-project` their volumes, even when the profile is not in .env.
set -eu
source_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
temp=$(mktemp -d)
project="foundry-ext-$$"
cleanup() {
  docker ps -aq --filter "label=com.docker.compose.project=$project" | xargs -r docker rm -f >/dev/null 2>&1 || true
  docker volume ls -q --filter "label=com.docker.compose.project=$project" | xargs -r docker volume rm >/dev/null 2>&1 || true
  rm -rf "$temp"
}
trap cleanup EXIT HUP INT TERM
mkdir -p "$temp/scripts" "$temp/compose.d"
cp "$source_dir/Makefile" "$source_dir/compose.yaml" "$source_dir/.env.example" "$temp/"
cp "$source_dir/scripts/compose.sh" "$source_dir/scripts/compose-files.sh" "$source_dir/scripts/reset-project.sh" "$temp/scripts/"
printf 'PROJECT_NAME=%s\nCOMPOSE_PROFILES=\n' "$project" > "$temp/.env"
cat > "$temp/compose.d/10-extra.yaml" <<'YAML'
services:
  extra:
    image: alpine:3.22
    command: ["sleep", "600"]
    profiles: [extra]
    volumes: [extra_data:/data]
volumes:
  extra_data:
YAML
containers() { docker ps -aq --filter "label=com.docker.compose.project=$project"; }
volumes() { docker volume ls -q --filter "label=com.docker.compose.project=$project"; }

(cd "$temp" && COMPOSE_PROFILES=extra sh scripts/compose.sh up -d extra)
[ -n "$(containers)" ] || { echo 'extension container did not start' >&2; exit 1; }
(cd "$temp" && make down)
[ -z "$(containers)" ] || { echo 'make down left the profiled extension running' >&2; exit 1; }
[ -n "$(volumes)" ] || { echo 'make down must keep volumes' >&2; exit 1; }

# reset-project needs a terminal for its confirmation: script(1) provides one.
(cd "$temp" && COMPOSE_PROFILES=extra sh scripts/compose.sh up -d extra)
(cd "$temp" && printf 'RESET %s\n' "$project" | script -qec 'sh scripts/reset-project.sh' /dev/null)
[ -z "$(containers)" ] || { echo 'reset-project left the profiled extension running' >&2; exit 1; }
[ -z "$(volumes)" ] || { echo "reset-project left volumes: $(volumes)" >&2; exit 1; }
[ ! -e "$temp/.env" ] || { echo 'reset-project did not finish' >&2; exit 1; }
echo 'PASS profiled compose.d extensions are removed by make down and make reset-project'
