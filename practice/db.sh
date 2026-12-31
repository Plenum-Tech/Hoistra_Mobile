#!/bin/sh
# The practice database: a small Postgres of its own, on this laptop only (127.0.0.1:55433).
# It never touches the Postgres that Homebrew runs, Docker, or any Hoistra database.
#
#   practice/db.sh start    start it (made on first use)
#   practice/db.sh stop     stop it
#   practice/db.sh status   is it running
set -eu
cd "$(dirname "$0")/.."
BIN="${PG_BIN:-/opt/homebrew/opt/postgresql@15/bin}"
DATA="$PWD/.data/pg"
PORT=55433
export LC_ALL=C  # Postgres on macOS refuses to start without a set locale
case "${1:-start}" in
  start)
    if [ ! -f "$DATA/PG_VERSION" ]; then
      printf 'cmms-local-only' > "$PWD/.data/.pw"
      "$BIN/initdb" -D "$DATA" -U cmms --pwfile="$PWD/.data/.pw" -A scram-sha-256 -E UTF8 --locale=C >/dev/null
      rm -f "$PWD/.data/.pw"
      printf "port = %s\nlisten_addresses = '127.0.0.1'\nunix_socket_directories = ''\nshared_buffers = 64MB\nmax_connections = 60\n" "$PORT" >> "$DATA/postgresql.conf"
    fi
    "$BIN/pg_ctl" -D "$DATA" status >/dev/null 2>&1 || "$BIN/pg_ctl" -D "$DATA" -l "$PWD/.data/pg.log" -w start >/dev/null
    echo "practice database on 127.0.0.1:$PORT" ;;
  stop) "$BIN/pg_ctl" -D "$DATA" -m fast stop ;;
  status) "$BIN/pg_ctl" -D "$DATA" status ;;
  *) echo "Usage: practice/db.sh start|stop|status" >&2; exit 2 ;;
esac
