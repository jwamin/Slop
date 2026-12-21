# n8n Desktop

An Electron app that opens a local n8n instance in its own window. Set up n8n
first with the [top-level README](../README.md).

## Run

```bash
npm install
npm start
```

To open another n8n instance, such as the
[Assistant stack](../n8n-assistant/):

```bash
N8N_URL=http://localhost:5680 npm start
```

## Behavior

- While n8n is down, the window shows "Waiting for n8n" and checks `/healthz`
  every 3 seconds. It loads the editor when n8n answers, including after a
  restart.
- n8n's OAuth credential popups open in the app, so they can report back to
  the editor. Other links open in your default browser.
- **Cmd+R** reloads. **Cmd+[** and **Cmd+]** go back and forward. The Go menu
  has **Open in Browser**.
- Only one instance runs. Opening it again focuses the existing window.
- The page runs with `contextIsolation` and `sandbox`, and without Node.js
  integration.

This is a development setup. It isn't packaged as a `.app`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `npm start` crashes: `Cannot read properties of undefined (reading 'setName')` | `ELECTRON_RUN_AS_NODE=1` is set. VS Code sets it for child processes | `npm start` unsets it already. Launch through `npm start` |
| `npm install` doesn't download Electron | npm skips dependency install scripts | `postinstall` runs Electron's installer. If Electron is still missing: `node node_modules/electron/install.js` |
