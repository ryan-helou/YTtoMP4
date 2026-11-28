#!/bin/sh
# Run Grab on this machine. No cookies needed here — YouTube only bot-blocks
# datacenter IPs, not home connections.
#
# Works on macOS and Linux. On Windows, run it from WSL or Git Bash.
set -e
cd "$(dirname "$0")"

say() { printf '%s\n' "$*"; }
die() { printf '\n  %s\n\n' "$*" >&2; exit 1; }

# ---------------------------------------------------------------- python
PY=""
for c in python3.13 python3.12 python3.11 python3.10 python3; do
  command -v "$c" >/dev/null 2>&1 || continue
  if "$c" -c 'import sys; sys.exit(0 if sys.version_info >= (3,10) else 1)' 2>/dev/null; then
    PY="$c"; break
  fi
done
if [ -z "$PY" ]; then
  have=$(python3 -c 'import sys;print(".".join(map(str,sys.version_info[:3])))' 2>/dev/null || echo "none")
  case "$(uname -s)" in
    Darwin) fix="brew install python@3.12" ;;
    Linux)  fix="sudo apt install python3.12-venv   (or your distro's python 3.10+)" ;;
    *)      fix="install Python 3.10 or newer from python.org" ;;
  esac
  die "Grab needs Python 3.10 or newer. Found: $have
  Install it with:  $fix"
fi

# ---------------------------------------------------------------- ffmpeg
if ! command -v ffmpeg >/dev/null 2>&1; then
  case "$(uname -s)" in
    Darwin) fix="brew install ffmpeg" ;;
    Linux)
      if   command -v apt  >/dev/null 2>&1; then fix="sudo apt install -y ffmpeg"
      elif command -v dnf  >/dev/null 2>&1; then fix="sudo dnf install -y ffmpeg"
      elif command -v pacman >/dev/null 2>&1; then fix="sudo pacman -S ffmpeg"
      else fix="install ffmpeg with your package manager"; fi ;;
    *) fix="install ffmpeg and put it on your PATH" ;;
  esac
  die "ffmpeg is missing — Grab needs it to join video and audio.
  Install it with:  $fix
  Then run ./run.sh again."
fi

# ---------------------------------------------------------------- deps
if [ ! -d .venv ]; then
  say "Setting up (one time, takes a minute)…"
  "$PY" -m venv .venv || die "Could not create the virtual environment.
  On Debian/Ubuntu this usually means the venv module is missing:  sudo apt install python3-venv"
  ./.venv/bin/pip install -q --disable-pip-version-check --upgrade pip
fi
./.venv/bin/pip install -q --disable-pip-version-check -r requirements.txt || die "Could not install dependencies. Check your internet connection and try again."

# yt-dlp goes stale fast — YouTube changes break it within weeks.
./.venv/bin/pip install -q --disable-pip-version-check --upgrade yt-dlp 2>/dev/null || true

# ---------------------------------------------------------------- port
PORT="${PORT:-8000}"
PORT=$(./.venv/bin/python -c "
import socket, sys
start = int(sys.argv[1])
for p in range(start, start + 20):
    s = socket.socket()
    try:
        s.bind(('0.0.0.0', p)); print(p); break
    except OSError:
        continue
    finally:
        s.close()
else:
    print(start)
" "$PORT")

# ---------------------------------------------------------------- address
LAN=""
case "$(uname -s)" in
  Darwin) LAN=$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || echo "") ;;
  Linux)  LAN=$(hostname -I 2>/dev/null | awk '{print $1}') ;;
esac

say ""
say "  Grab is running:"
say "    This computer:  http://localhost:$PORT"
[ -n "$LAN" ] && say "    Phone or tablet on the same Wi-Fi:  http://$LAN:$PORT"
say ""
say "  Ctrl-C to stop."
say ""

if command -v open >/dev/null 2>&1; then
  ( sleep 2; open "http://localhost:$PORT" >/dev/null 2>&1 || true ) &
elif command -v xdg-open >/dev/null 2>&1; then
  ( sleep 2; xdg-open "http://localhost:$PORT" >/dev/null 2>&1 || true ) &
fi

# 0.0.0.0 so other devices on your Wi-Fi can reach it too.
PORT="$PORT" exec ./.venv/bin/python -c "
import os, uvicorn, main
uvicorn.run(main.app, host='0.0.0.0', port=int(os.environ['PORT']))
"
