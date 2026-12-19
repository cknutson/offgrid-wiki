#!/bin/bash
# offgrid-wiki — Mac Kiwix server (optional). Serves Wikipedia from this Mac to phones/tablets on the same Wi-Fi.
# Use when away from home or when the Linux server is down. Press Ctrl-C to stop.
KIT="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$KIT/offgrid-wiki.conf" ] || { echo "No offgrid-wiki.conf yet — run setup first"; exit 1; }
source "$KIT/offgrid-wiki.conf"
PORT="${KIWIX_PORT:-8080}"
ZIMS=("$KIT"/zim/*.zim)
[ -e "${ZIMS[0]}" ] || { echo "No .zim file in $KIT/zim"; exit 1; }
[ -x "$KIT/mac/bin/kiwix-serve" ] || { echo "kiwix-serve is missing — run mac/setup.sh first"; exit 1; }
echo "Wikipedia is being served from this Mac. On a phone on the same Wi-Fi, open:"
for IF in en0 en1 bridge100; do IP="$(ipconfig getifaddr "$IF" 2>/dev/null)"; [ -n "$IP" ] && echo "    http://$IP:$PORT"; done
echo "(On this Mac: http://localhost:$PORT)"
exec caffeinate -i "$KIT/mac/bin/kiwix-serve" --port "$PORT" "${ZIMS[@]}"
