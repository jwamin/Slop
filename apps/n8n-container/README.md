# n8n-container

Run [n8n](https://n8n.io) on macOS with
[Apple `container`](https://github.com/apple/container) instead of Docker,
with a desktop window to open it in.

| Folder | What it is |
|---|---|
| [`n8n-desktop/`](n8n-desktop/) | Electron app that opens your local n8n in its own window |
| [`n8n-assistant/`](n8n-assistant/) | n8n with the n8n Assistant (sandbox service, runners, SearXNG), translated from n8n's Docker Compose file |

```
┌──────────────────── macOS ─────────────────────┐
│  n8n Desktop (Electron)                        │
│        │ http://localhost:5678                 │
│        ▼                                       │
│  container VM: n8n ─────────────────────────┐  │
│                                             │  │
│  Ollama (127.0.0.1:11434)  ◄────────────────┘  │
│           via host.container.internal          │
└────────────────────────────────────────────────┘
```

## Requirements

- macOS on Apple silicon
- Apple `container` 1.x. Version 0.5.x can't unpack current n8n images
- Node.js and npm, for the desktop app
- `sudo`, once, to register DNS domains

## Setup

### 1. Install Apple `container`

Download the signed installer from the
[releases page](https://github.com/apple/container/releases). To upgrade, stop
and uninstall the old version first, keeping your data:

```bash
container system stop
uninstall-container.sh -k
sudo installer -pkg ~/Downloads/container-<version>-installer-signed.pkg -target /
container system start
container --version
```

### 2. Register DNS domains

Inside a container, `127.0.0.1` is the container itself. These two domains let
containers reach your Mac and each other:

```bash
# host.container.internal -> your Mac's localhost (for Ollama and other host services)
sudo container system dns create host.container.internal --localhost 203.0.113.113

# <name>.test -> other containers (the Assistant stack needs this)
sudo container system dns create test
```

Set `test` as the default domain in `~/.config/container/config.toml`:

```toml
[dns]
domain = "test"
```

Then restart `container`:

```bash
container system stop && container system start
```

### 3. Run n8n

```bash
container volume create n8n_data

# New volumes belong to root, but n8n runs as 'node' (uid 1000).
container run --rm --user root --entrypoint sh \
  -v n8n_data:/home/node/.n8n docker.io/n8nio/n8n:latest \
  -c 'chown -R node:node /home/node/.n8n'

container run -d --name n8n -p 5678:5678 \
  -v n8n_data:/home/node/.n8n \
  docker.io/n8nio/n8n:latest
```

Open http://localhost:5678. For day-to-day use:

```bash
container start n8n
container stop n8n
container logs n8n
container ls -a
```

Your data stays in the `n8n_data` volume when you remove and recreate the
container.

### 4. Open it in the desktop app

```bash
cd n8n-desktop
npm install
npm start
```

See [`n8n-desktop/README.md`](n8n-desktop/README.md).

### 5. Optional: n8n with the Assistant

```bash
n8n-assistant/up.sh
```

This starts a second n8n on http://localhost:5680. See
[`n8n-assistant/README.md`](n8n-assistant/README.md).

## Connect to Ollama

Set the Ollama credential's **Base URL** in n8n to:

```
http://host.container.internal:11434
```

Ollama accepts `.internal` host names, so you don't need to change Ollama's
config. It can keep listening on `127.0.0.1` only.

## Check networking

```bash
container exec n8n node -e '
require("dns").lookup("n8n.io",(e,a)=>console.log("public dns:",e?e.code:a));
require("dns").lookup("host.container.internal",(e,a)=>console.log("host dns:",e?e.code:a));
fetch("https://n8n.io").then(r=>console.log("internet:",r.status)).catch(e=>console.log("internet:",e.cause?.code));
fetch("http://host.container.internal:11434/api/version").then(r=>r.text()).then(t=>console.log("ollama:",t)).catch(e=>console.log("ollama:",e.cause?.code))'
```

A healthy result shows an address for both DNS lines, `internet: 200`, and
Ollama's version.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Media type application/vnd.oci.image.layer.v1.tar+zstd not supported` | `container` is older than 1.x | Upgrade `container` |
| n8n exits with `EACCES ... /home/node/.n8n/config` | The volume belongs to root | Run the `chown` command from step 3 |
| No DNS or internet inside any container | A VPN service holds port 53 on the host. Mullvad's `mullvad-daemon` does this even when disconnected. See apple/container#402 and #283 | Stop that service, then restart `container`. For Mullvad: `sudo launchctl unload /Library/LaunchDaemons/net.mullvad.daemon.plist`. To keep it off after reboots: `sudo launchctl disable system/net.mullvad.daemon` |
| Ollama: `ECONNREFUSED 127.0.0.1:11434` | The URL points at the container itself | Use `http://host.container.internal:11434` |
| `refusing insecure credential exchange ... docker.n8n.io` | `docker.n8n.io` redirects authentication to Docker Hub, and `container` refuses that redirect | Pull from `docker.io/n8nio/n8n` |
| A container name doesn't resolve | Names resolve only under a registered domain | Use `<name>.test`, or start the container with `--dns-search test` |

To find what holds port 53:

```bash
netstat -anv -p udp | grep '\.53 '
```

Only `mDNSResponder` on `*.53` should appear.

## Current configuration

The machine this repository was built on, as of 2026-11-21:

| Item | Value |
|---|---|
| `container` | 1.7.1 |
| n8n container | `n8n`, n8n 2.48.7, port 5678, 4 CPUs, 1 GB |
| n8n volume | `n8n_data`, owned by `node` |
| DNS domains | `host.container.internal` (to 203.0.113.113). `test` is the default domain in `config.toml`, but not yet registered |
| Ollama | Homebrew service on `127.0.0.1:11434` |
| VPN | Mullvad service stopped, because it breaks container DNS |
| Assistant stack | Images pulled: n8n 2.48.7, sandbox service 1.16.0. Not started yet |
| Electron | 45.4.1 |
