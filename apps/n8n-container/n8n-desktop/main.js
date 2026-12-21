const { app, BrowserWindow, Menu, shell, net } = require('electron');

const N8N_URL = process.env.N8N_URL || 'http://localhost:5678';
const n8nOrigin = new URL(N8N_URL).origin;
const RETRY_MS = 3000;

let mainWindow;
let retryTimer;

const offlinePage = `data:text/html;charset=utf-8,${encodeURIComponent(`<!doctype html>
<html><head><meta charset="utf-8"><title>n8n</title>
<style>
  :root { color-scheme: light dark; }
  body { margin: 0; height: 100vh; display: grid; place-items: center;
         font: 15px -apple-system, system-ui, sans-serif; background: Canvas; color: CanvasText; }
  .box { text-align: center; max-width: 420px; }
  h1 { font-size: 20px; margin: 0 0 8px; }
  p { opacity: .7; line-height: 1.5; }
  code { font-family: ui-monospace, monospace; }
</style></head>
<body><div class="box">
  <h1>Waiting for n8n</h1>
  <p>Nothing is answering at <code>${N8N_URL}</code>.<br>
  Start it with <code>container start n8n</code>. This window connects when n8n is up.</p>
</div></body></html>`)}`;

async function isUp() {
	try {
		const res = await net.fetch(`${N8N_URL}/healthz`, { cache: 'no-store' });
		return res.ok;
	} catch {
		return false;
	}
}

async function connect() {
	clearTimeout(retryTimer);
	if (!mainWindow || mainWindow.isDestroyed()) return;

	if (await isUp()) {
		mainWindow.loadURL(N8N_URL);
	} else {
		if (!mainWindow.webContents.getURL().startsWith('data:')) mainWindow.loadURL(offlinePage);
		retryTimer = setTimeout(connect, RETRY_MS);
	}
}

function createWindow() {
	mainWindow = new BrowserWindow({
		width: 1440,
		height: 900,
		minWidth: 900,
		minHeight: 600,
		title: 'n8n',
		backgroundColor: '#1f1f1f',
		titleBarStyle: 'default',
		webPreferences: {
			contextIsolation: true,
			sandbox: true,
			nodeIntegration: false,
		},
	});

	const { webContents } = mainWindow;

	// window.open() with features (n8n's OAuth credential popups) stays in-app so
	// the popup can post back to the editor. Plain new-tab links go to the browser.
	webContents.setWindowOpenHandler(({ url, disposition }) => {
		if (disposition === 'new-window') {
			return { action: 'allow', overrideBrowserWindowOptions: { width: 600, height: 760 } };
		}
		shell.openExternal(url);
		return { action: 'deny' };
	});

	// Keep the main window on n8n; send other in-page navigations to the browser.
	webContents.on('will-navigate', (event, url) => {
		if (new URL(url).origin !== n8nOrigin) {
			event.preventDefault();
			shell.openExternal(url);
		}
	});

	// n8n stopped or restarted while the window was open.
	webContents.on('did-fail-load', (_e, code, _desc, url, isMainFrame) => {
		if (isMainFrame && code !== -3 && !url.startsWith('data:')) connect();
	});

	mainWindow.on('closed', () => {
		clearTimeout(retryTimer);
		mainWindow = null;
	});

	connect();
}

function buildMenu() {
	const isMac = process.platform === 'darwin';
	const template = [
		...(isMac ? [{ role: 'appMenu' }] : []),
		{ role: 'fileMenu' },
		{ role: 'editMenu' },
		{
			label: 'View',
			submenu: [
				{ label: 'Reload', accelerator: 'CmdOrCtrl+R', click: () => connect() },
				{ role: 'forceReload' },
				{ role: 'toggleDevTools' },
				{ type: 'separator' },
				{ role: 'resetZoom' },
				{ role: 'zoomIn' },
				{ role: 'zoomOut' },
				{ type: 'separator' },
				{ role: 'togglefullscreen' },
			],
		},
		{
			label: 'Go',
			submenu: [
				{ label: 'Back', accelerator: 'CmdOrCtrl+[', click: () => mainWindow?.webContents.navigationHistory.goBack() },
				{ label: 'Forward', accelerator: 'CmdOrCtrl+]', click: () => mainWindow?.webContents.navigationHistory.goForward() },
				{ type: 'separator' },
				{ label: 'Open in Browser', click: () => shell.openExternal(mainWindow?.webContents.getURL() || N8N_URL) },
			],
		},
		{ role: 'windowMenu' },
	];
	Menu.setApplicationMenu(Menu.buildFromTemplate(template));
}

app.setName('n8n');

if (!app.requestSingleInstanceLock()) {
	app.quit();
} else {
	app.on('second-instance', () => {
		if (mainWindow) {
			if (mainWindow.isMinimized()) mainWindow.restore();
			mainWindow.focus();
		}
	});

	app.whenReady().then(() => {
		buildMenu();
		createWindow();
		app.on('activate', () => {
			if (BrowserWindow.getAllWindows().length === 0) createWindow();
		});
	});

	app.on('window-all-closed', () => {
		if (process.platform !== 'darwin') app.quit();
	});
}
