#!/bin/sh
# The practice server for the phone app: the CMMS from ../Hoistra_CMMS with its phone part on, the practice database, invented data.
#   practice/server.sh start         on this Mac only (the Android emulator reaches it at http://10.0.2.2:8730)
#   practice/server.sh start --lan   also for real phones on the same Wi-Fi
#   practice/server.sh fresh         empty the practice database and build the sample company again, with today's dates
#   practice/server.sh stop | status
# A second one beside it, for tests (its database is made and removed by them):  PRACTICE_PORT=8741 PRACTICE_DB=cmms_phone_test_91 practice/server.sh fresh
set -e
export LC_ALL=C
here=$(cd "$(dirname "$0")/.." && pwd)
cmms="$here/../Hoistra_CMMS/backend"
port=${PRACTICE_PORT:-8730}
db=${PRACTICE_DB:-cmms}
data="$here/.data"
mkdir -p "$data"
secret="$data/secret"
[ -f "$secret" ] || { umask 077; head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$secret"; }
[ "$db" = cmms ] || data="$data/$db"
mkdir -p "$data/files"
export CMMS_DATABASE_URL="postgresql://cmms:cmms-local-only@127.0.0.1:55433/$db" CMMS_AUTH_MODE=local CMMS_JWT_SECRET="$(cat "$secret")" CMMS_FILES_DIR="$data/files" \
  CMMS_PHONE=true CMMS_PHONE_NAME="Hoistra practice" CMMS_READ_ONLY=false CMMS_PRACTICE_PASSWORD="${CMMS_PRACTICE_PASSWORD:-practice-1234}"
unset CMMS_TODAY CMMS_BLOB_CONNECTION PLENUM_DB_DSN
export PGTZ=UTC  # Hoistra's database keeps its times in UTC; this laptop's Postgres would use the laptop's own clock
pid() { [ -f "$data/server.pid" ] && kill -0 "$(cat "$data/server.pid")" 2>/dev/null && cat "$data/server.pid"; }

case "$1" in
  start)
    "$here/practice/db.sh" start >/dev/null
    if pid >/dev/null; then echo "already on, http://127.0.0.1:$port"; exit 0; fi
    host=127.0.0.1; [ "$2" = "--lan" ] && host=0.0.0.0
    cd "$cmms"
    .venv/bin/python -m app.phone.practice --tables
    nohup .venv/bin/python -m uvicorn app.main:app --host $host --port $port >"$data/server.log" 2>&1 &
    echo $! > "$data/server.pid"
    for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do sleep 0.4; grep -q "startup complete" "$data/server.log" && break; done
    pid >/dev/null && echo "on, http://127.0.0.1:$port  (sign in as maya@practice.example, password $CMMS_PRACTICE_PASSWORD)" || { tail -20 "$data/server.log"; exit 1; }
    [ $host = 0.0.0.0 ] && echo "phones on this Wi-Fi: http://$(ipconfig getifaddr en0):$port" || true ;;
  stop) p=$(pid) && kill "$p" && rm -f "$data/server.pid" && echo off || echo "was off" ;;
  fresh)
    was=$(pid || true); [ -n "$was" ] && "$0" stop
    "$here/practice/db.sh" start >/dev/null
    rm -rf "$data/files"; mkdir -p "$data/files"
    (cd "$cmms" && .venv/bin/python -m app.phone.practice --fresh)
    [ -n "$was" ] && "$0" start || true ;;
  status) pid >/dev/null && echo "on, port $port" || echo off ;;
  *) echo "use: $0 start [--lan] | stop | fresh | status"; exit 1 ;;
esac
