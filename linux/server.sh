#!/usr/bin/env bash
# offgrid-wiki — Linux server. Manages the always-on services that linux/setup.sh installs:
#   offgrid-wiki-kiwix  Wikipedia website for browsers and phones    http://<server>:KIWIX_PORT
#   offgrid-wiki-mcp    Wikipedia search tool for AI apps            http://<server>:MCP_PORT/mcp
#
#        bash linux/server.sh status      are they up? which addresses to use
#        bash linux/server.sh logs        follow the logs (Ctrl-C to quit)
#   sudo bash linux/server.sh restart     e.g. after replacing the .zim
#   sudo bash linux/server.sh stop|start
#   sudo bash linux/server.sh uninstall   stop and remove the services (keeps all files)
set -euo pipefail
KIT="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$KIT/offgrid-wiki.conf" ] || { echo "No offgrid-wiki.conf yet — run setup first"; exit 1; }
source "$KIT/offgrid-wiki.conf"
KIWIX_PORT="${KIWIX_PORT:-8080}"; MCP_PORT="${MCP_PORT:-8000}"
UNITS=(offgrid-wiki-kiwix offgrid-wiki-mcp)

say()       { printf '\n==> %s\n' "$*"; }
need_root() { [ "$(id -u)" = 0 ] || { echo "Run with sudo:  sudo bash $0 $1"; exit 1; }; }
code()      { curl -s -m 3 -o /dev/null -w '%{http_code}' "$1" || true; }

status() {
  say "Services"
  for u in "${UNITS[@]}"; do printf '  %-18s %s\n' "$u" "$(systemctl is-active "$u" 2>/dev/null || true)"; done
  say "Checks (from this machine)"
  printf '  website  http://127.0.0.1:%s/      HTTP %s\n' "$KIWIX_PORT" "$(code "http://127.0.0.1:$KIWIX_PORT/")"
  printf '  AI tool  http://127.0.0.1:%s/mcp   HTTP %s  (any number but 000 means it is listening)\n' "$MCP_PORT" "$(code "http://127.0.0.1:$MCP_PORT/mcp")"
  say "Addresses for other devices"
  for ip in $(hostname -I 2>/dev/null); do
    case "$ip" in *:*) continue ;; esac
    echo "  website  http://$ip:$KIWIX_PORT"
    echo "  AI tool  http://$ip:$MCP_PORT/mcp   (Mac: HOME_SERVER=\"$ip\" or this machine's hostname)"
  done
}

case "${1:-}" in
  status)              status ;;
  logs)                journalctl -u offgrid-wiki-kiwix -u offgrid-wiki-mcp -f ;;
  start|stop|restart)  need_root "$1"; systemctl "$1" "${UNITS[@]}"; [ "$1" = stop ] || { sleep 3; status; } ;;
  uninstall)           need_root uninstall
                       systemctl disable --now "${UNITS[@]}" 2>/dev/null || true
                       rm -f /etc/systemd/system/offgrid-wiki-kiwix.service /etc/systemd/system/offgrid-wiki-mcp.service /etc/offgrid-wiki/mcp.env
                       systemctl daemon-reload
                       echo "Services removed. The repo, the .zim and the installed tools are untouched." ;;
  *)                   sed -n '2,10p' "$0"; exit 1 ;;
esac
