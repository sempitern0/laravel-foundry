#!/usr/bin/env sh
set -eu
repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT HUP INT TERM
mkdir -p "$temp/project/scripts" "$temp/project/app" "$temp/bin"
cp "$repo/scripts/preflight.sh" "$temp/project/scripts/"
cat > "$temp/project/.env" <<'ENV'
PROJECT_NAME="videoapp"
DB_ENGINE="mariadb"
QUEUE_ENGINE="database"
MAIL_ENGINE="mailpit"
DB_UI="phpmyadmin"
HTTPS_ENABLED="1"
LOCAL_DOMAIN="videoapp.test"
HTTP_PORT=18080
HTTPS_PORT=18443
DB_UI_PORT=18081
MAILPIT_PORT=18025
ENV
touch "$temp/project/app/artisan" "$temp/project/app/composer.json"
cat > "$temp/bin/docker" <<'DOCKER'
#!/bin/sh
if [ "$1" = compose ]; then printf 'web\ncaddy-local\nmailpit\nphpmyadmin\n';fi
DOCKER
chmod +x "$temp/bin/docker"
(cd "$temp/project"; PATH="$temp/bin:$PATH" sh scripts/preflight.sh run)
printf '\nHTTP_PORT=18443\n' >> "$temp/project/.env"
if (cd "$temp/project"; PATH="$temp/bin:$PATH" sh scripts/preflight.sh run); then
 echo 'Duplicate port was not rejected' >&2;exit 1
fi
echo 'PASS preflight valid config and conflicting ports'

# Port probing: a docker stub with no running services, so every port is checked.
mkdir -p "$temp/probe/scripts" "$temp/probe/app" "$temp/probe-bin"
cp "$repo/scripts/preflight.sh" "$temp/probe/scripts/"
touch "$temp/probe/app/artisan" "$temp/probe/app/composer.json"
printf '#!/bin/sh\nexit 0\n' > "$temp/probe-bin/docker"
chmod +x "$temp/probe-bin/docker"
cat > "$temp/probe/.env" <<'ENV'
PROJECT_NAME="videoapp"
DB_ENGINE="sqlite"
QUEUE_ENGINE="database"
MAIL_ENGINE="log"
DB_UI="none"
HTTPS_ENABLED="0"
HTTP_PORT=18080
VITE_PORT=18173
ENV
# sitecustomize makes bind() fail with PROBE_ERROR, independent of host privileges and free ports.
cat > "$temp/sitecustomize.py" <<'PY'
import errno, os, socket
def bind(self, address):
    code = getattr(errno, os.environ["PROBE_ERROR"])
    raise OSError(code, os.strerror(code))
socket.socket.bind = bind
PY
probe() {
 (cd "$temp/probe"; PATH="$temp/probe-bin:$PATH" PYTHONPATH="$temp" PROBE_ERROR="$1" sh scripts/preflight.sh run) > "$temp/result" 2>&1
}
ss_stub() { printf '#!/bin/sh\n%s\n' "$1" > "$temp/probe-bin/ss"; chmod +x "$temp/probe-bin/ss"; }
fail() { echo "$1" >&2; cat "$temp/result" >&2; exit 1; }

ss_stub 'exit 0'
probe EACCES || fail 'Privileged free port rejected'
ss_stub 'echo "LISTEN 0 4096 0.0.0.0:18080 0.0.0.0:*"'
if probe EACCES; then fail 'Privileged occupied port was not rejected'; fi
grep -q 'Port 18080 is occupied (HTTP_PORT)' "$temp/result" || fail 'Missing occupied message'
ss_stub 'exit 1'
probe EACCES || fail 'Unverifiable privileged port rejected'
grep -q 'Cannot probe port 18080 (HTTP_PORT): permission denied' "$temp/result" || fail 'Missing warning'
rm -f "$temp/probe-bin/ss"
if probe EADDRINUSE; then fail 'Occupied port was not rejected'; fi
grep -q 'Port 18080 is occupied (HTTP_PORT)' "$temp/result" || fail 'Missing occupied message'
if probe EADDRNOTAVAIL; then fail 'Unprobeable port was not rejected'; fi
grep -q 'Cannot probe port 18080 (HTTP_PORT)' "$temp/result" || fail 'Missing probe error'
echo 'PASS preflight port probe errors'
