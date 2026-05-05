# DLAM (Electron)

Minimal [Electron](https://www.electronjs.org/) desktop shell that loads **[DLAM](https://dlam.rabbit.tech/)** ([https://dlam.rabbit.tech/](https://dlam.rabbit.tech/)) in a native window.

## Requirements

- [Node.js](https://nodejs.org/) (LTS recommended)

## Setup

```bash
npm install
```

## Run

```bash
npm start
```

This starts Electron and opens the remote app in a `BrowserWindow` (1280×800 by default).

## Troubleshooting

### `ELECTRON_RUN_AS_NODE`

If `require('electron')` fails or `app` is undefined, your environment may set `ELECTRON_RUN_AS_NODE=1`, which runs the Electron binary in plain Node mode. The `npm start` script unsets it for this project. To fix it globally:

```bash
unset ELECTRON_RUN_AS_NODE
```

Remove it from your shell config (e.g. `~/.zshrc`) if you do not need it.

### Linux: running as root

Chromium may refuse to run without a sandbox. If you see an error about root and `--no-sandbox`, run:

```bash
env -u ELECTRON_RUN_AS_NODE ./node_modules/.bin/electron . --no-sandbox
```

Prefer running as a normal user when possible.

## License

ISC (see `package.json`).
