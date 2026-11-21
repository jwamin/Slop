# AGENTS.md

Guidance for coding agents that work in this repository. Read `README.md` for
the full setup.

## Layout

| Path | What it is |
|---|---|
| `README.md` | Setting up Apple `container` and n8n, current configuration, troubleshooting |
| `n8n-desktop/` | Electron app for a local n8n |
| `n8n-assistant/` | n8n with the Assistant, as `container` commands (`up.sh`, `down.sh`) |

## n8n-desktop

- `main.js` is the whole Electron main process. There is no preload script,
  renderer code or build step.
- The window loads `N8N_URL` (default `http://localhost:5678`). n8n runs in
  Apple `container`, not in this repository.
- The renderer runs with `contextIsolation`, `sandbox` and no
  `nodeIntegration`. Keep it that way. The app loads remote content.

Run these in `n8n-desktop/`:

```bash
npm install   # postinstall downloads the Electron binary
npm start     # runs: env -u ELECTRON_RUN_AS_NODE electron .
```

- Launch the app with `npm start` only. Agent shells inside VS Code inherit
  `ELECTRON_RUN_AS_NODE=1`. With it set, `require('electron')` returns a path
  string and the app crashes on startup.
- Start the app in the background. It keeps running until someone quits it.
- To check that n8n is up: `curl -s http://localhost:5678/healthz`.

## Apple container

- The CLI is `container`, not `docker`. There is no Compose, no
  `--privileged` and no `--add-host`. Check `container <cmd> --help` before
  you use a flag.
- Each container is its own lightweight VM. `container exec <name> ...` runs
  commands inside it. The n8n image has `sh`, `node` and `ping`. It has no
  `nslookup` or `curl`, so use `node -e` for network checks.
- New named volumes belong to root. Images that run as a non-root user need a
  one-off `chown`. See the README.
- Inside a container, `127.0.0.1` is the container itself. Reach the Mac with
  `host.container.internal` (mapped to 203.0.113.113).
- Container names resolve only under the `test` domain (`foo.test`, or bare
  `foo` with `--dns-search test`).
- Pull n8n from `docker.io/n8nio/n8n:<version>`. Pulls from `docker.n8n.io`
  can fail on authentication.

## Commands that need the user

These need `sudo` or change the whole machine. Give the user the command and
the reason. Do not run them yourself:

- `sudo container system dns create|delete ...`
- `sudo installer ...` and `uninstall-container.sh`
- `sudo launchctl ...` (Mullvad and other system services)
- `sudo pfctl ...`

You may run `container system stop && container system start` without asking,
but it stops every running container. Restart the ones that were running.

## Known problems

- **Mullvad VPN breaks container DNS and internet.** Its service binds port 53,
  and the macOS DNS proxy for containers then can't start. If containers can't
  resolve names, check `netstat -anv -p udp | grep '\.53 '` before you look
  anywhere else.
- `container system dns create` reloads `/etc/pf.conf`. That was not the cause
  of the network failure. Don't chase it again.

## n8n-assistant

- `up.sh` is a translation of n8n's `docker/get-n8n-compose.yml`. When you
  change it, keep it in step with that file.
- Keep the container names `sandbox-api` and `sandbox-runner-1`, because the
  mTLS certificates name them.
- `n8n-assistant/.env` holds secrets. Never print it, commit it or copy it.

## Public repository

This repository is public. Do not commit secrets, `.env` files, API keys or
personal details.

## Keep the README current

When you change the container setup, update **Current configuration** in the
top-level `README.md` with the date.
