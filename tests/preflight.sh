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
real_py=$(command -v python3)
free_port=$("$real_py" -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
probe_env() {
 cat > "$temp/probe/.env" <<ENV
PROJECT_NAME="videoapp"
DB_ENGINE="sqlite"
QUEUE_ENGINE="database"
MAIL_ENGINE="log"
DB_UI="none"
HTTPS_ENABLED="0"
HTTP_PORT=$1
VITE_PORT=$free_port
ENV
}
# python3 whose bind() fails as an unprivileged user would on a port below 1024.
cat > "$temp/probe-bin/python3" <<PYSTUB
#!/bin/sh
exec "$real_py" -c '
import errno,socket,sys
class S(socket.socket):
    def bind(self,a):
        if a[1] == 443: raise OSError(errno.EACCES,"Permission denied")
        return super().bind(a)
socket.socket=S
src=sys.stdin.read(); sys.argv=sys.argv[1:]
exec(compile(src,"<preflight>","exec"),{"__name__":"__main__"})' "\$@"
PYSTUB
chmod +x "$temp/probe-bin/docker" "$temp/probe-bin/python3"
probe() { (cd "$temp/probe"; PATH="$temp/probe-bin:$PATH" sh scripts/preflight.sh run 2>&1); }
ss_stub() { printf '#!/bin/sh\n%s\n' "$1" > "$temp/probe-bin/ss"; chmod +x "$temp/probe-bin/ss"; }

probe_env 443
ss_stub 'exit 0'
out=$(probe) || { echo "Privileged free port rejected: $out" >&2;exit 1; }
ss_stub 'echo "LISTEN 0 4096 0.0.0.0:443 0.0.0.0:*"'
if out=$(probe); then echo 'Privileged occupied port was not rejected' >&2;exit 1; fi
ss_stub 'exit 1'
out=$(probe) || { echo "Unverifiable privileged port rejected: $out" >&2;exit 1; }
case "$out" in *'[WARN] Could not check port 443'*) :;; *) echo "Missing warning: $out" >&2;exit 1;; esac
rm -f "$temp/probe-bin/ss"

# A port really in use must still be rejected.
busy=$("$real_py" -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
"$real_py" -c 'import socket,sys,time;s=socket.socket();s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1);s.bind(("127.0.0.1",int(sys.argv[1])));s.listen();time.sleep(30)' "$busy" &
holder=$!
sleep 1
probe_env "$busy"
if out=$(probe); then kill "$holder";echo 'Occupied port was not rejected' >&2;exit 1; fi
kill "$holder"
case "$out" in *"Port $busy is occupied"*) :;; *) echo "Unexpected output: $out" >&2;exit 1;; esac
echo 'PASS preflight privileged ports and real conflicts'
