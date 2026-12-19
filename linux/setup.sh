#!/usr/bin/env bash
# offgrid-wiki — Linux setup. Run while online:  sudo bash linux/setup.sh
# Safe to run again any time (after changing offgrid-wiki.conf or replacing the .zim).
# Works wherever this repo lives. Settings: offgrid-wiki.conf in the repo root (copied from offgrid-wiki.conf.example on first run).
#
#  1. Installs curl/openssl if missing, and kiwix-tools (package manager, else official binaries into linux/bin/)
#  2. Installs uv and openzim-mcp (the Wikipedia search tool)   [sudo UPGRADE=1 bash linux/setup.sh to upgrade]
#  3. Creates the shared MCP_TOKEN in offgrid-wiki.conf (if empty)
#  4. Installs two always-on services and (re)starts them — manage them with linux/server.sh
#       offgrid-wiki-kiwix  Wikipedia website for browsers and phones    http://<server>:KIWIX_PORT
#       offgrid-wiki-mcp    Wikipedia search tool for AI apps            http://<server>:MCP_PORT/mcp
set -euo pipefail
KIT="$(cd "$(dirname "$0")/.." && pwd)"
CONF="$KIT/offgrid-wiki.conf"
[ -f "$CONF" ] || { cp "$KIT/offgrid-wiki.conf.example" "$CONF"; chown "${SUDO_USER:-root}" "$CONF"; echo "created offgrid-wiki.conf from offgrid-wiki.conf.example"; }
source "$CONF"
KIWIX_PORT="${KIWIX_PORT:-8080}"; MCP_PORT="${MCP_PORT:-8000}"
RUN_USER="${SUDO_USER:-$(id -un)}"
RUN_HOME="$(getent passwd "$RUN_USER" | cut -d: -f6)"
OZ="$RUN_HOME/.local/bin/openzim-mcp"
ENV_FILE=/etc/offgrid-wiki/mcp.env

say()      { printf '\n==> %s\n' "$*"; }
as_user()  { sudo -u "$RUN_USER" -H bash -c "export PATH=\"\$HOME/.local/bin:\$PATH\"; $*"; }
set_conf() {  # set_conf KEY VALUE — rewrite one line of offgrid-wiki.conf
  local tmp; tmp="$(mktemp)"
  awk -v k="$1" -v v="$2" '$0 ~ "^"k"=" {print k"=\""v"\""; done=1; next} {print} END {if (!done) print k"=\""v"\""}' "$CONF" > "$tmp" \
    && cat "$tmp" > "$CONF"; rm -f "$tmp"
}
pkg_install() {  # pkg_install <package>... — via whichever package manager this system has
  if   command -v apt-get >/dev/null; then apt-get update -qq && apt-get install -y "$@"
  elif command -v dnf     >/dev/null; then dnf install -y "$@"
  elif command -v pacman  >/dev/null; then pacman -S --noconfirm --needed "$@"
  else return 1; fi
}
find_kiwix() { command -v kiwix-serve 2>/dev/null || { [ -x "$KIT/linux/bin/kiwix-serve" ] && echo "$KIT/linux/bin/kiwix-serve"; } || true; }

[ "$(id -u)" = 0 ] || { echo "Run with sudo:  sudo bash $0"; exit 1; }
compgen -G "$KIT/zim/*.zim" >/dev/null || { echo "!! no .zim in $KIT/zim — copy it from the Mac first (see README.md)"; exit 1; }
exec > >(tee "$KIT/linux/setup.log") 2>&1

say "Prerequisites"
for tool in curl openssl; do
  command -v "$tool" >/dev/null || pkg_install "$tool" || { echo "!! couldn't install $tool — install it and re-run"; exit 1; }
done
echo "curl, openssl"

say "kiwix-tools"
[ -n "$(find_kiwix)" ] || pkg_install kiwix-tools || true
if [ -z "$(find_kiwix)" ]; then
  case "$(uname -m)" in x86_64) ARCH=x86_64 ;; aarch64|arm64) ARCH=aarch64 ;; *) echo "!! unsupported CPU $(uname -m)"; exit 1 ;; esac
  mkdir -p "$KIT/linux/bin"
  curl -fL "https://download.kiwix.org/release/kiwix-tools/kiwix-tools_linux-$ARCH.tar.gz" | tar -xz -C "$KIT/linux/bin" --strip-components 1
  chown -R "$RUN_USER" "$KIT/linux/bin"
fi
KIWIX="$(find_kiwix)"; [ -n "$KIWIX" ] || { echo "!! couldn't install kiwix-serve"; exit 1; }
echo "$KIWIX"

say "uv + openzim-mcp (for user $RUN_USER)"
as_user 'command -v uv >/dev/null || curl -LsSf https://astral.sh/uv/install.sh | sh'
as_user "command -v openzim-mcp >/dev/null && [ \"${UPGRADE:-0}\" != 1 ] || uv tool install --upgrade --python 3.12 openzim-mcp"
[ -x "$OZ" ] || { echo "!! openzim-mcp not found at $OZ"; exit 1; }
echo "$OZ"

say "Shared token"
if [ -z "${MCP_TOKEN:-}" ]; then
  MCP_TOKEN="$(openssl rand -hex 32 2>/dev/null || tr -dc a-f0-9 </dev/urandom | head -c 64)"
  set_conf MCP_TOKEN "$MCP_TOKEN"
  echo "created in offgrid-wiki.conf — copy MCP_TOKEN into the Mac's offgrid-wiki.conf and re-run mac/setup.sh"
else
  echo "already set"
fi
mkdir -p "$(dirname "$ENV_FILE")"
( umask 077; printf 'OPENZIM_MCP_AUTH_TOKEN=%s\nOPENZIM_MCP_PORT=%s\n' "$MCP_TOKEN" "$MCP_PORT" > "$ENV_FILE" )

PORT_ARG=""
if "$OZ" --help 2>&1 | grep -q -- '--port'; then PORT_ARG="--port $MCP_PORT"
elif [ "$MCP_PORT" != 8000 ]; then echo "!! this openzim-mcp has no --port flag; it may ignore MCP_PORT=$MCP_PORT and use 8000"; fi

say "Always-on services"
cat > /etc/systemd/system/offgrid-wiki-kiwix.service <<UNIT
[Unit]
Description=offgrid-wiki: Wikipedia website (kiwix-serve)
After=network-online.target
Wants=network-online.target

[Service]
User=$RUN_USER
WorkingDirectory=$KIT
ExecStart=/bin/bash -c 'exec "$KIWIX" --port $KIWIX_PORT "$KIT"/zim/*.zim'
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
UNIT
cat > /etc/systemd/system/offgrid-wiki-mcp.service <<UNIT
[Unit]
Description=offgrid-wiki: Wikipedia search tool for AI apps (openzim-mcp over HTTP)
After=network-online.target
Wants=network-online.target

[Service]
User=$RUN_USER
WorkingDirectory=$KIT
EnvironmentFile=$ENV_FILE
ExecStart=$OZ --mode advanced --transport http --host 0.0.0.0 $PORT_ARG "$KIT/zim"
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable offgrid-wiki-kiwix offgrid-wiki-mcp >/dev/null
systemctl restart offgrid-wiki-kiwix offgrid-wiki-mcp
echo "installed; they start at every boot"
sleep 3

if command -v ufw >/dev/null && ufw status 2>/dev/null | grep -q "Status: active"; then
  echo; echo "Firewall (ufw) is on. To let the Mac and phones in:  sudo ufw allow $KIWIX_PORT/tcp && sudo ufw allow $MCP_PORT/tcp"
fi
bash "$KIT/linux/server.sh" status
