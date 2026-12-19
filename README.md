# offgrid-wiki

All of English Wikipedia plus a local AI that can search it — no internet needed.

- **Linux server** (always on, the main one): serves Wikipedia as a website to every browser and phone in the house, and as a search tool any AI app on the network can use.
- **MacBook** (self-contained backup): its own copy of Wikipedia, the Kiwix reader, and oMLX running Qwen 4 locally. Works with the power and internet out, on solar or battery.

```mermaid
flowchart LR
  subgraph Linux["Linux server (always on)"]
    Z1[(zim/*.zim)] --> K[offgrid-wiki-kiwix<br/>:8080 website]
    Z1 --> M[offgrid-wiki-mcp<br/>:8000/mcp search tool]
  end
  subgraph Mac["MacBook (works off-grid)"]
    Z2[(zim/*.zim)] --> O[openzim-mcp<br/>started by oMLX]
    O --> Q[oMLX + Qwen 4]
    Z2 --> R[Kiwix app]
  end
  P[Phones / browsers] --> K
  Q -. WIKI_SOURCE=home .-> M
```

By default the Mac's AI reads the Mac's own copy (`WIKI_SOURCE="auto"`): it's faster and keeps working when the server or network is down. Set `WIKI_SOURCE="home"` to use the server instead.

## Contents

- [What's in the repo](#whats-in-the-repo)
- [What's not in git, and where to get it](#whats-not-in-git-and-where-to-get-it)
- [Requirements](#requirements)
- [Mac setup](#mac-setup)
- [Linux server setup](#linux-server-setup)
- [Using it](#using-it)
- [Saving power (solar / battery)](#saving-power-solar--battery)
- [Maintenance](#maintenance)
- [What the setup scripts change outside the repo](#what-the-setup-scripts-change-outside-the-repo)
- [Troubleshooting](#troubleshooting)
- [Security](#security)
- [Uninstalling](#uninstalling)

## What's in the repo

| Path | What it is |
|---|---|
| `offgrid-wiki.conf.example` | Settings template. Setup copies it to `offgrid-wiki.conf` (git-ignored) on first run. |
| `mac/setup.sh` | Mac setup: installs tools and connects oMLX and LM Studio to Wikipedia. Safe to re-run. |
| `mac/server.sh` | Optional: serves Wikipedia from the Mac to phones (away from home, or when the server is down). |
| `linux/setup.sh` | Linux setup: installs tools and two always-on services. Safe to re-run. |
| `linux/server.sh` | Manages the Linux services: `status`, `logs`, `restart`, `stop`, `start`, `uninstall`. |

All scripts work out their own location, so the repo can live anywhere. If you move it, re-run that machine's setup. Run everything from a terminal; each setup writes a `setup.log` next to itself.

### Settings (`offgrid-wiki.conf`)

| Setting | Default | Meaning |
|---|---|---|
| `HOME_SERVER` | `""` | Linux server's hostname or IP, e.g. `server.lan` or `192.168.86.50` |
| `WIKI_SOURCE` | `auto` | Which Wikipedia the Mac's AI uses. `auto`: the Mac's own `.zim` if present, else the server. `home`: always the server. `local`: always the Mac's own copy. |
| `KIWIX_PORT` | `8080` | Wikipedia website port (Linux server and `mac/server.sh`) |
| `MCP_PORT` | `8000` | AI search tool port on the Linux server |
| `MCP_TOKEN` | `""` | Shared password for the AI search tool. Created automatically by whichever setup runs first; must match on both machines. |

Re-run the setup on a machine after changing its settings.

## What's not in git, and where to get it

| Path | Size | How to get it |
|---|---|---|
| `zim/*.zim` | ~127 GB | Download Wikipedia (below), or copy from the other machine |
| `mac/bin/` | ~25 MB | `mac/setup.sh` gets kiwix-tools for macOS automatically |
| `linux/bin/` | ~25 MB | `linux/setup.sh` creates it only if the package manager has no `kiwix-tools` |
| `offgrid-wiki.conf` | tiny | Created from the example on first setup; holds your token |
| `*.log` | tiny | Written by the setup scripts |

### Downloading Wikipedia

1. Go to <https://download.kiwix.org/zim/wikipedia/>.
2. Pick the newest `wikipedia_en_all_maxi_YYYY-MM.zim` (all articles with images, ~127 GB). Smaller options: `..._all_nopic_...` (no images), `..._all_mini_...` (article intros only).
3. Download it into `zim/`. For a file this big, use something that can resume after an interruption, for example:
   ```bash
   cd ~/Workspace/offgrid-wiki/zim
   curl -L -C - -O https://download.kiwix.org/zim/wikipedia/wikipedia_en_all_maxi_YYYY-MM.zim
   ```
   If the transfer drops, run the same command again to resume.
4. Keep exactly one Wikipedia `.zim` in `zim/` (the website and search tool serve everything in that folder).

Only download it once: copy it to the other machine over your home network (see [Linux server setup](#linux-server-setup)).

## Requirements

**Mac**
- Apple Silicon. This one: 16-inch MacBook Pro (2023), M2 Max, 64 GB.
- macOS 15 or later (for oMLX).
- Disk: ~127 GB for Wikipedia plus the models you keep (Qwen 4 6-bit ~49 GB, 4-bit ~35 GB, Glimmer 1.5 4-bit ~20 GB).
- [Homebrew](https://brew.sh).

**Linux server**
- x86_64 or ARM64 with systemd, `sudo`, `curl`.
- ~130 GB free disk.
- On the same home network as the Mac and phones.

## Mac setup

Do all of this while you have internet.

### 1. Install oMLX and the models

```bash
brew tap jundot/omlx https://github.com/jundot/omlx
brew install jundot/omlx/omlx
omlx start
```

Open the oMLX dashboard (<http://localhost:8000>) and download these from its model downloads page (they come from Hugging Face and land in `~/.omlx/models`):

| Model | Size | Use |
|---|---|---|
| `mlx-community/Qwen4-35B-A3B-oQ6e-mtp` | ~49 GB | Main model. Fast, handles the Wikipedia tool well. |
| `mlx-community/Qwen4-35B-A3B-oQ4e-mtp` | ~35 GB | Low-power option for solar/battery |
| `mlx-community/Muse-Glimmer-1.5-30B-MLX-4bit` | ~20 GB | Optional second model; slower (dense), good at agent-style tasks |

Notes:
- The Qwen 4 builds load fine with **Trust Remote Code off** (oMLX loads their code itself).
- Load one model at a time; two together exceed what the GPU can use.

### 2. Install the apps (optional but recommended)

- **Kiwix** (Wikipedia reader, lowest-power way to look things up): Mac App Store or <https://kiwix.org>. If you download the `.dmg` into `~/Downloads`, `mac/setup.sh` installs it for you.
- **LM Studio** (backup AI app): <https://lmstudio.ai>. Same: leave the `.dmg` in `~/Downloads` and setup installs it.

### 3. Get the repo and Wikipedia

```bash
mkdir -p ~/Workspace && cd ~/Workspace
# copy or clone the repo here as ~/Workspace/offgrid-wiki
mkdir -p offgrid-wiki/zim   # then download the .zim into it (see above)
```

### 4. Configure and run setup

```bash
cd ~/Workspace/offgrid-wiki
cp offgrid-wiki.conf.example offgrid-wiki.conf   # (setup does this too if you skip it)
# edit offgrid-wiki.conf: set HOME_SERVER="<your server>"
bash mac/setup.sh
```

`mac/setup.sh`:
1. Installs LM Studio and Kiwix from `.dmg` files in `~/Downloads`, if they aren't installed yet.
2. Gets kiwix-tools for macOS into `mac/bin/` (from `~/Downloads/kiwix-tools_macos-arm64*.tar.gz`, else download.kiwix.org).
3. Installs [uv](https://docs.astral.sh/uv/) and [openzim-mcp](https://pypi.org/project/openzim-mcp/), the tool that lets an AI search a `.zim` file.
4. Creates `MCP_TOKEN` in `offgrid-wiki.conf` if it's empty.
5. Picks the Wikipedia source (`WIKI_SOURCE`) and writes the `wikipedia` tool into oMLX's and LM Studio's configs.
6. Installs oMLX's MCP add-on and points oMLX's settings at its tool config, stopping and restarting oMLX only if it was running and something changed.
7. If the source is the server, checks that it's reachable.

After this, **just start oMLX normally — the `wikipedia` tool loads with it.**

### 5. Test it offline

1. Turn Wi-Fi off.
2. Open Kiwix and search for something.
3. Open <http://localhost:8000/admin/chat>, load Qwen 4, and ask: *"Look it up on Wikipedia: how do I purify water without power?"*

## Linux server setup

### 1. Copy the repo and Wikipedia to the server

Wired Ethernet makes the 127 GB copy much faster. From the Mac:

```bash
rsync -avh --progress ~/Workspace/offgrid-wiki/ <you>@<server>:~/offgrid-wiki/
```

This copies everything, including `zim/` and your `offgrid-wiki.conf` (with the token), so both machines match. If the copy gets interrupted, run the same command again to resume.

### 2. Run setup

```bash
sudo bash ~/offgrid-wiki/linux/setup.sh
```

`linux/setup.sh`:
1. Installs kiwix-tools from the package manager (apt, dnf or pacman), or downloads the official binaries into `linux/bin/`.
2. Installs uv and openzim-mcp for your user.
3. Creates `MCP_TOKEN` in `offgrid-wiki.conf` if it's empty. If that happens, copy the token into the Mac's `offgrid-wiki.conf` and re-run `mac/setup.sh`.
4. Installs two systemd services that start at every boot, and (re)starts them:
   - `offgrid-wiki-kiwix`: Wikipedia website on `KIWIX_PORT` (8080)
   - `offgrid-wiki-mcp`: AI search tool on `MCP_PORT` (8000), path `/mcp`, protected by `MCP_TOKEN`
5. Shows the status and the addresses to use.

If the server's firewall (ufw) is on, it tells you the command to open the two ports.

### 3. Check it

```bash
bash ~/offgrid-wiki/linux/server.sh status
```

Then open `http://<server>:8080` on a phone. To have the Mac's AI use the server, set `WIKI_SOURCE="home"` in the Mac's `offgrid-wiki.conf` and re-run `mac/setup.sh`.

### Managing the services

```bash
bash linux/server.sh status          # are they up? which addresses?
bash linux/server.sh logs            # follow the logs (Ctrl-C to quit)
sudo bash linux/server.sh restart    # e.g. after replacing the .zim
sudo bash linux/server.sh stop|start
sudo bash linux/server.sh uninstall  # remove the services (keeps all files)
```

## Using it

### Look something up (lowest power)

- **At home:** open `http://<server>:8080` in any browser or phone.
- **On the Mac:** open Kiwix and search. Works with Wi-Fi off. If its library is empty: *File → Open…* → `zim/` → the `.zim` file.

### Ask the AI

1. Start oMLX (`omlx start`, or the menu bar app) and load Qwen 4.
2. Open <http://localhost:8000/admin/chat>, or any chat app connected to oMLX.
3. Ask, e.g. *"Look it up on Wikipedia: how do I purify water without power?"* Starting with "Look it up on Wikipedia:" makes it search instead of answering from memory.

Other chat apps can use oMLX at `http://localhost:8000/v1` with the API key from the oMLX dashboard.

**Backup app:** open LM Studio, load a model, and make sure the `wikipedia` integration (plug icon) is on.

### Read on phones

- **At home:** the server already serves `http://<server>:8080`. Nothing to start.
- **Away from home, or the server is down:**
  1. Put the Mac and phones on the same Wi-Fi. A travel router works without internet; phone hotspots usually won't turn on without cell service.
  2. Run `bash mac/server.sh` and leave it running (Ctrl-C to stop). It keeps the Mac awake while it runs.
  3. On each phone, open the `http://…:8080` address it prints.

## Saving power (solar / battery)

- Use Kiwix for plain lookups; it uses almost nothing. Use the AI when you need reasoning.
- Use the 4-bit Qwen 4 (`oQ4e-mtp`), Low Power Mode, and low screen brightness.
- Unload the model in oMLX when you're not using it. That frees ~30 GB of memory and stops the drain.
- The laptop charges over USB-C PD: a 100 W+ USB-C output from a solar power station charges it directly. It draws much more while the AI is writing an answer than at idle.

## Maintenance

| When | Do |
|---|---|
| After `brew upgrade omlx` | Re-run `bash mac/setup.sh`. Upgrading oMLX removes its MCP add-on. |
| After moving or renaming the repo | Re-run the setup on that machine. |
| After changing `offgrid-wiki.conf` | Re-run the setup on that machine (and keep both machines' values the same). |
| Every few months | Offline test: Wi-Fi off, one Kiwix search and one AI question on the Mac. |
| Now and then, while online | Update openzim-mcp: `UPGRADE=1 bash mac/setup.sh` and `sudo UPGRADE=1 bash linux/setup.sh` |
| Once or twice a year | Refresh Wikipedia (below). |

### Refreshing Wikipedia

1. Download the new `.zim` into `zim/` on one machine (see [Downloading Wikipedia](#downloading-wikipedia)).
2. Delete the old `.zim` so only one is left.
3. Copy the new one to the other machine: `rsync -avh --progress --delete ~/Workspace/offgrid-wiki/zim/ <you>@<server>:~/offgrid-wiki/zim/`
4. On the server: `sudo bash linux/server.sh restart`. The Mac picks it up the next time oMLX starts.

## What the setup scripts change outside the repo

**Mac**

| Path | What |
|---|---|
| `~/.local/bin/uv`, `~/.local/bin/openzim-mcp` | Installed by uv |
| `~/.omlx/mcp.json` | oMLX's tool config: the `wikipedia` tool |
| `~/.omlx/settings.json` | `mcp.config_path` and `mcp.expose_tools` set. Your original is saved once as `settings.json.orig`. |
| oMLX's Python (`/opt/homebrew/opt/omlx/libexec`) | The `mcp` package added |
| `~/.lmstudio/mcp.json` | The `wikipedia` entry (other entries untouched) |
| `/Applications/LM Studio.app`, `/Applications/Kiwix.app` | Installed if missing and the `.dmg` is in `~/Downloads` |

**Linux**

| Path | What |
|---|---|
| `~/.local/bin/uv`, `~/.local/bin/openzim-mcp` | Installed by uv, for the user who ran `sudo` |
| `kiwix-tools` package, or `linux/bin/` | Installed if missing |
| `/etc/systemd/system/offgrid-wiki-kiwix.service`, `offgrid-wiki-mcp.service` | The two services |
| `/etc/offgrid-wiki/mcp.env` | The token for the search tool (readable by root only) |

## Troubleshooting

**The AI answers from memory instead of searching Wikipedia**
- Start your question with "Look it up on Wikipedia:".
- Check that oMLX loaded the tool: `grep -i mcp ~/.omlx/logs/server.log | tail`.
- Check `~/.omlx/mcp.json` exists and `mcp.config_path` in `~/.omlx/settings.json` points to it. Re-run `bash mac/setup.sh` if not.
- If oMLX's built-in chat page doesn't use tools, use a chat app that supports MCP tools against `http://localhost:8000/v1`, or LM Studio.

**The Mac can't reach the server (`WIKI_SOURCE="home"`)**
- On the server: `bash linux/server.sh status`. Both services should be `active`.
- Check `HOME_SERVER` in the Mac's `offgrid-wiki.conf`.
- Firewall: `sudo ufw allow 8080/tcp && sudo ufw allow 8000/tcp` (or your ports).
- HTTP 401 from the search tool means the tokens don't match: copy `MCP_TOKEN` from one machine's `offgrid-wiki.conf` to the other's and re-run both setups.

**A port is already in use**
- Change `KIWIX_PORT` or `MCP_PORT` in `offgrid-wiki.conf` on both machines and re-run both setups. (If openzim-mcp doesn't support `--port`, setup warns you and it stays on 8000.)

**Kiwix (Mac app) shows an empty library**
- *File → Open…* → `zim/` → the `.zim` file.

**A service won't start on Linux**
- `bash linux/server.sh logs`, or `journalctl -u offgrid-wiki-mcp -n 50`.

**Anything else**
- Read `mac/setup.log` or `linux/setup.log`.

## Security

- `offgrid-wiki.conf` holds `MCP_TOKEN`, the password for the server's AI search tool. It's git-ignored; don't commit it.
- The website (8080) has no login. Keep both ports on your home network only, and don't forward them to the internet.
- oMLX has its own API key (in its dashboard) for apps that use the model.

## Uninstalling

**Linux:** `sudo bash linux/server.sh uninstall`, then optionally `uv tool uninstall openzim-mcp` and remove the repo.

**Mac:**
```bash
cp ~/.omlx/settings.json.orig ~/.omlx/settings.json   # with oMLX stopped
rm ~/.omlx/mcp.json
uv tool uninstall openzim-mcp
```
Then remove the `wikipedia` entry from `~/.lmstudio/mcp.json` and delete the repo.
