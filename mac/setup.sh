#!/bin/bash
# offgrid-wiki — Mac setup. Run while online. Safe to run again any time (only changes what's out of date).
# Works wherever this repo lives. Settings: offgrid-wiki.conf in the repo root (copied from offgrid-wiki.conf.example on first run).
#
#  1. Installs LM Studio and Kiwix from their installers in ~/Downloads (if not installed)
#  2. Unpacks kiwix-tools into mac/bin/ (for mac/server.sh)
#  3. Installs uv and openzim-mcp (the Wikipedia search tool)   [UPGRADE=1 bash mac/setup.sh to upgrade]
#  4. Creates the shared MCP_TOKEN in offgrid-wiki.conf (if empty)
#  5. Connects oMLX and LM Studio to Wikipedia (this Mac's .zim or the Linux server, per WIKI_SOURCE)
set -uo pipefail
KIT="$(cd "$(dirname "$0")/.." && pwd)"
CONF="$KIT/offgrid-wiki.conf"
[ -f "$CONF" ] || { cp "$KIT/offgrid-wiki.conf.example" "$CONF"; echo "created offgrid-wiki.conf from offgrid-wiki.conf.example"; }
exec > >(tee "$KIT/mac/setup.log") 2>&1
export PATH="$HOME/.local/bin:/opt/homebrew/bin:$PATH"
source "$CONF"

say() { printf '\n==> %s\n' "$*"; }
set_conf() {  # set_conf KEY VALUE — rewrite one line of offgrid-wiki.conf
  local tmp; tmp="$(mktemp)"
  awk -v k="$1" -v v="$2" '$0 ~ "^"k"=" {print k"=\""v"\""; done=1; next} {print} END {if (!done) print k"=\""v"\""}' "$CONF" > "$tmp" \
    && cat "$tmp" > "$CONF"; rm -f "$tmp"
}
install_from_dmg() {  # install_from_dmg "<dmg glob>" "<App name>"
  if [ -d "/Applications/$2.app" ]; then echo "$2: installed"; return; fi
  local dmg mnt
  dmg="$(ls -t $1 2>/dev/null | head -1)"
  [ -z "$dmg" ] && { echo "$2: not installed and no installer in ~/Downloads (optional)"; return; }
  mnt="$(hdiutil attach -nobrowse -readonly "$dmg" | awk -F'\t' '/\/Volumes\//{print $NF}' | tail -1)"
  ditto "$(ls -d "$mnt"/*.app | head -1)" "/Applications/$2.app" && echo "$2: installed from $dmg"
  hdiutil detach "$mnt" -quiet
}

say "Apps"
install_from_dmg "$HOME/Downloads/LM-Studio-*.dmg" "LM Studio"
install_from_dmg "$HOME/Downloads/kiwix-macos*.dmg" "Kiwix"

say "kiwix-tools"
if [ -x "$KIT/mac/bin/kiwix-serve" ]; then
  echo "in $KIT/mac/bin"
else
  mkdir -p "$KIT/mac/bin"
  TGZ="$(ls -t "$HOME"/Downloads/kiwix-tools_macos-arm64*.tar.gz 2>/dev/null | head -1)"
  if [ -n "$TGZ" ]; then
    tar -xzf "$TGZ" -C "$KIT/mac/bin" --strip-components 1 && echo "unpacked $TGZ"
  else
    curl -fL "https://download.kiwix.org/release/kiwix-tools/kiwix-tools_macos-arm64.tar.gz" | tar -xz -C "$KIT/mac/bin" --strip-components 1 \
      && echo "downloaded from download.kiwix.org" \
      || echo "!! couldn't get kiwix-tools (only needed for mac/server.sh) — download kiwix-tools_macos-arm64 from https://download.kiwix.org/release/kiwix-tools/ to ~/Downloads and re-run"
  fi
  xattr -dr com.apple.quarantine "$KIT/mac/bin" 2>/dev/null
fi

say "uv + openzim-mcp"
command -v uv >/dev/null || curl -LsSf https://astral.sh/uv/install.sh | sh
if ! command -v openzim-mcp >/dev/null || [ "${UPGRADE:-0}" = 1 ]; then
  uv tool install --upgrade --python 3.12 openzim-mcp
fi
OZ="$(command -v openzim-mcp || true)"
[ -n "$OZ" ] || { echo "!! openzim-mcp is not installed — check the output above"; exit 1; }
echo "$OZ"

say "Shared token"
if [ -z "${MCP_TOKEN:-}" ]; then
  MCP_TOKEN="$(openssl rand -hex 32)"; set_conf MCP_TOKEN "$MCP_TOKEN"; echo "created in offgrid-wiki.conf"
else
  echo "already set"
fi

say "Wikipedia source for this Mac's AI"
ZIMS=("$KIT"/zim/*.zim); HAVE_ZIM=0; [ -e "${ZIMS[0]}" ] && HAVE_ZIM=1
case "${WIKI_SOURCE:-auto}" in
  local) SRC=local ;;
  home)  SRC=home ;;
  *)     if [ "$HAVE_ZIM" = 1 ]; then SRC=local; else SRC=home; fi ;;
esac
[ "$SRC" = local ] && [ "$HAVE_ZIM" = 0 ] && { echo "!! WIKI_SOURCE=local but there's no .zim in $KIT/zim"; exit 1; }
[ "$SRC" = home ] && [ -z "${HOME_SERVER:-}" ] && { echo "!! set HOME_SERVER in offgrid-wiki.conf"; exit 1; }
MCP_URL="http://${HOME_SERVER:-}:${MCP_PORT:-8000}/mcp"
if [ "$SRC" = local ]; then echo "this Mac's .zim ($KIT/zim)"; else echo "Linux server ($MCP_URL)"; fi

say "oMLX MCP support"
OMLX_PY=/opt/homebrew/opt/omlx/libexec/bin/python3
if [ -x "$OMLX_PY" ]; then
  if "$OMLX_PY" -c "import mcp" 2>/dev/null; then echo "installed"; else "$OMLX_PY" -m pip install mcp; fi
else
  echo "oMLX (Homebrew) not found — skipping oMLX"
fi

say "AI app configs"
MCP_JSON="$HOME/.omlx/mcp.json"
BEFORE="$(shasum "$MCP_JSON" 2>/dev/null)"
uv run --no-project --python 3.12 python - "$SRC" "$OZ" "$KIT/zim" "$MCP_URL" "$MCP_TOKEN" <<'PY'
import json, os, sys
src, oz, zim, url, token = sys.argv[1:6]
home = os.path.expanduser("~")
if src == "local":
    omlx = {"command": oz, "args": ["--mode", "advanced", zim], "timeout": 60}
    lms  = {"command": oz, "args": ["--mode", "advanced", zim]}
else:
    hdr  = {"Authorization": f"Bearer {token}"}
    omlx = {"transport": "streamable-http", "url": url, "headers": hdr, "timeout": 60}
    lms  = {"url": url, "headers": hdr}

def write(path, data):
    new = json.dumps(data, indent=2) + "\n"
    old = open(path).read() if os.path.exists(path) else None
    if new == old:
        print("unchanged:", path); return
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, "w").write(new); print("updated:  ", path)

if os.path.isdir(os.path.join(home, ".omlx")):
    write(os.path.join(home, ".omlx/mcp.json"), {"servers": {"wikipedia": omlx}, "max_tool_calls": 10})
lm = os.path.join(home, ".lmstudio/mcp.json")
cfg = json.load(open(lm)) if os.path.exists(lm) else {}
cfg.setdefault("mcpServers", {})["wikipedia"] = lms
write(lm, cfg)
PY
AFTER="$(shasum "$MCP_JSON" 2>/dev/null)"

say "oMLX settings"
SETTINGS="$HOME/.omlx/settings.json"
if [ -f "$SETTINGS" ]; then
  NEED_SETTINGS=1
  uv run --no-project --python 3.12 python -c 'import json,sys; s=json.load(open(sys.argv[1])).get("mcp") or {}; sys.exit(0 if s.get("config_path")==sys.argv[2] and s.get("expose_tools") else 1)' "$SETTINGS" "$MCP_JSON" && NEED_SETTINGS=0
  RUNNING=0; curl -s -m 2 -o /dev/null http://127.0.0.1:8000/health && RUNNING=1
  if [ "$NEED_SETTINGS" = 0 ] && [ "$BEFORE" = "$AFTER" ]; then
    echo "already connected — nothing to do"
  else
    [ "$RUNNING" = 1 ] && { echo "stopping oMLX to apply changes"; omlx stop; sleep 3; }
    if [ "$NEED_SETTINGS" = 1 ]; then
      [ -f "$SETTINGS.orig" ] || cp "$SETTINGS" "$SETTINGS.orig"   # one-time backup of your original settings
      uv run --no-project --python 3.12 python -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); m=s.setdefault("mcp",{}); m["config_path"]=sys.argv[2]; m["expose_tools"]=True; json.dump(s,open(p,"w"),indent=2)' "$SETTINGS" "$MCP_JSON"
      echo "oMLX now loads $MCP_JSON every time it starts"
    fi
    [ "$RUNNING" = 1 ] && { echo "starting oMLX"; omlx start; }
  fi
else
  echo "no oMLX settings yet — open oMLX once, then re-run this"
fi

if [ "$SRC" = home ]; then
  say "Linux server check"
  CODE="$(curl -s -m 3 -o /dev/null -w '%{http_code}' "$MCP_URL")"
  if [ "$CODE" = 000 ]; then echo "!! can't reach $MCP_URL — is the Linux server running? (linux/server.sh status)"; else echo "reachable (HTTP $CODE)"; fi
fi

say "Done. Start oMLX whenever you like — the 'wikipedia' tool loads with it."
echo "Test: http://localhost:8000/admin/chat  →  \"Look it up on Wikipedia: how do I purify water without power?\""
