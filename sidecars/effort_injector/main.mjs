/**
 * Zero-dependency Node 24 CDP Sidecar Injector for Antigravity Effort Slider.
 *
 * - Connects strictly to localhost CDP (default 127.0.0.1:9229)
 * - Injects `client-bundle.js` into Antigravity Hub main windows only (skips webviews/devtools)
 * - Registers `Page.addScriptToEvaluateOnNewDocument` so reloads auto-recover
 * - Cleanly unmounts injected DOM/styles from all targets on SIGTERM/SIGINT (disable/uninstall)
 */

import { existsSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = dirname(fileURLToPath(import.meta.url));
const PLUGIN_ROOT = join(__dirname, "..", "..");
const CONFIG_PATH = join(PLUGIN_ROOT, "config.json");
const PREFS_PATH = join(PLUGIN_ROOT, "user-settings.json");
const STATUS_PATH = join(PLUGIN_ROOT, "runtime-status.json");
const BUNDLE_PATH = join(__dirname, "client-bundle.js");

function loadSavedPrefs() {
  try {
    if (existsSync(PREFS_PATH)) {
      const parsed = JSON.parse(readFileSync(PREFS_PATH, "utf8"));
      if (parsed && typeof parsed === "object") return parsed;
    }
  } catch {
    /* ignore corrupted prefs */
  }
  return null;
}

function savePrefsToDisk(jsonStr) {
  try {
    const parsed = JSON.parse(String(jsonStr));
    if (parsed && typeof parsed === "object") {
      writeFileSync(PREFS_PATH, JSON.stringify(parsed, null, 2) + "\n", "utf8");
    }
  } catch {
    /* ignore invalid payload */
  }
}

function loadConfig() {
  const defaults = { cdpHost: "127.0.0.1", cdpPort: 9229, pollIntervalMs: 2500 };
  try {
    if (existsSync(CONFIG_PATH)) {
      const parsed = JSON.parse(readFileSync(CONFIG_PATH, "utf8"));
      return {
        cdpHost: "127.0.0.1", /* Strictly localhost loopback */
        cdpPort: Number(parsed.cdpPort) > 0 && Number(parsed.cdpPort) <= 65535 ? Number(parsed.cdpPort) : defaults.cdpPort,
        pollIntervalMs: Number(parsed.pollIntervalMs) >= 1000 ? Number(parsed.pollIntervalMs) : defaults.pollIntervalMs,
      };
    }
  } catch {
    /* fallback to defaults */
  }
  return defaults;
}

function writeStatus(status) {
  try {
    writeFileSync(STATUS_PATH, JSON.stringify({ ...status, updatedAt: new Date().toISOString() }, null, 2) + "\n", "utf8");
  } catch {
    /* non-fatal */
  }
}

/**
 * Decide whether a CDP target is an Antigravity Hub main UI page (never inject into guest browser webviews or devtools).
 */
export function isAntigravityHubTarget(target) {
  if (!target || target.type !== "page") return false;
  const url = String(target.url || "");
  if (!url) return false;
  if (url.startsWith("devtools://") || url.startsWith("chrome-extension://") || url.startsWith("about:") || url.startsWith("data:")) {
    return false;
  }
  /* Hub UI is served over localhost / 127.0.0.1 or antigravity custom scheme */
  return /^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?(\/|$)/i.test(url) || /^antigravity:/i.test(url);
}

class CdpSession {
  constructor(wsUrl, targetId) {
    this.wsUrl = wsUrl;
    this.targetId = targetId;
    this.ws = null;
    this.nextId = 1;
    this.pending = new Map();
    this.scriptIdentifier = null;
    this.closed = false;
  }

  connect() {
    return new Promise((resolve, reject) => {
      const ws = new WebSocket(this.wsUrl);
      this.ws = ws;
      const timer = setTimeout(() => {
        try { ws.close(); } catch { /* ignore */ }
        reject(new Error("CDP WebSocket connect timeout"));
      }, 5000);

      ws.addEventListener("open", () => {
        clearTimeout(timer);
        resolve();
      });

      ws.addEventListener("error", (err) => {
        clearTimeout(timer);
        reject(err instanceof Error ? err : new Error("CDP WebSocket error"));
      });

      ws.addEventListener("message", (event) => {
        try {
          const msg = JSON.parse(String(event.data));
          if (msg.method === "Runtime.bindingCalled" && msg.params && msg.params.name === "__aesSavePrefs") {
            savePrefsToDisk(msg.params.payload);
            return;
          }
          if (msg.id && this.pending.has(msg.id)) {
            const { resolve: res, reject: rej, timer: t } = this.pending.get(msg.id);
            this.pending.delete(msg.id);
            clearTimeout(t);
            if (msg.error) rej(new Error(msg.error.message || JSON.stringify(msg.error)));
            else res(msg.result);
          }
        } catch {
          /* ignore malformed frames */
        }
      });

      ws.addEventListener("close", () => {
        this.closed = true;
        this.pending.forEach(({ reject: rej, timer: t }) => {
          clearTimeout(t);
          rej(new Error("CDP connection closed"));
        });
        this.pending.clear();
      });
    });
  }

  send(method, params = {}) {
    if (this.closed || !this.ws || this.ws.readyState !== WebSocket.OPEN) {
      return Promise.reject(new Error("CDP socket not open"));
    }
    const id = this.nextId++;
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        this.pending.delete(id);
        reject(new Error("CDP timeout: " + method));
      }, 6000);
      this.pending.set(id, { resolve, reject, timer });
      this.ws.send(JSON.stringify({ id, method, params }));
    });
  }

  async inject(bundleSource, bundleMtimeMs) {
    await this.send("Page.enable");
    await this.send("Runtime.enable");
    try {
      await this.send("Runtime.addBinding", { name: "__aesSavePrefs" });
    } catch {
      /* binding may already exist */
    }
    const savedPrefs = loadSavedPrefs();
    const preloadPrefix = savedPrefs
      ? `window.__AES_INITIAL_PREFS__ = ${JSON.stringify(savedPrefs)};\n`
      : "";
    const fullSource = preloadPrefix + bundleSource;

    if (this.scriptIdentifier) {
      try {
        await this.send("Page.removeScriptToEvaluateOnNewDocument", { identifier: this.scriptIdentifier });
      } catch {
        /* ignore */
      }
      this.scriptIdentifier = null;
    }
    const added = await this.send("Page.addScriptToEvaluateOnNewDocument", { source: fullSource });
    if (added && added.identifier) this.scriptIdentifier = added.identifier;
    await this.send("Runtime.evaluate", {
      expression: fullSource,
      awaitPromise: false,
      silent: false,
    });
    this.injectedMtimeMs = bundleMtimeMs || Date.now();
  }

  async teardown() {
    try {
      if (this.scriptIdentifier) {
        await this.send("Page.removeScriptToEvaluateOnNewDocument", { identifier: this.scriptIdentifier });
        this.scriptIdentifier = null;
      }
      await this.send("Runtime.evaluate", {
        expression: "window.__AGY_EFFORT_SLIDER__ && window.__AGY_EFFORT_SLIDER__.unmount && window.__AGY_EFFORT_SLIDER__.unmount();",
      });
    } catch {
      /* target may already be gone */
    } finally {
      this.close();
    }
  }

  close() {
    this.closed = true;
    try {
      if (this.ws) this.ws.close();
    } catch {
      /* ignore */
    }
  }
}

const sessions = new Map();
let shuttingDown = false;
let pollTimer = null;

function readBundleSource() {
  if (!existsSync(BUNDLE_PATH)) {
    throw new Error("Missing client bundle: " + BUNDLE_PATH);
  }
  return readFileSync(BUNDLE_PATH, "utf8");
}

async function pollOnce() {
  if (shuttingDown) return;
  const cfg = loadConfig();
  const listUrl = `http://${cfg.cdpHost}:${cfg.cdpPort}/json/list`;

  let targets = null;
  try {
    const resp = await fetch(listUrl, { signal: AbortSignal.timeout(1500) });
    if (!resp.ok) throw new Error("HTTP " + resp.status);
    targets = await resp.json();
  } catch (err) {
    writeStatus({
      state: "waiting_for_cdp",
      cdpAddress: `${cfg.cdpHost}:${cfg.cdpPort}`,
      attachedTargets: sessions.size,
      message: "Waiting for Antigravity to be launched with --remote-debugging-port=" + cfg.cdpPort,
      error: String(err && err.message ? err.message : err),
    });
    return;
  }

  const hubTargets = Array.isArray(targets) ? targets.filter(isAntigravityHubTarget) : [];
  const aliveIds = new Set(hubTargets.map((t) => t.id));

  for (const [id, sess] of sessions.entries()) {
    if (!aliveIds.has(id) || sess.closed) {
      sess.close();
      sessions.delete(id);
    }
  }

  let bundleSource = null;
  let bundleMtimeMs = 0;
  try {
    bundleMtimeMs = statSync(BUNDLE_PATH).mtimeMs;
  } catch {
    bundleMtimeMs = 0;
  }

  for (const target of hubTargets) {
    if (!target.webSocketDebuggerUrl) continue;
    const existing = sessions.get(target.id);
    if (existing && !existing.closed) {
      if (bundleMtimeMs && existing.injectedMtimeMs !== bundleMtimeMs) {
        try {
          if (bundleSource === null) bundleSource = readBundleSource();
          await existing.inject(bundleSource, bundleMtimeMs);
        } catch {
          /* retry next poll */
        }
      }
      continue;
    }
    try {
      if (bundleSource === null) bundleSource = readBundleSource();
      const session = new CdpSession(target.webSocketDebuggerUrl, target.id);
      await session.connect();
      await session.inject(bundleSource, bundleMtimeMs);
      sessions.set(target.id, session);
    } catch (err) {
      writeStatus({
        state: "inject_error",
        cdpAddress: `${cfg.cdpHost}:${cfg.cdpPort}`,
        attachedTargets: sessions.size,
        error: String(err && err.message ? err.message : err),
      });
    }
  }

  writeStatus({
    state: sessions.size > 0 ? "injected" : "cdp_connected_no_hub_target",
    cdpAddress: `${cfg.cdpHost}:${cfg.cdpPort}`,
    attachedTargets: sessions.size,
    targetIds: Array.from(sessions.keys()),
  });
}

async function shutdown() {
  if (shuttingDown) return;
  shuttingDown = true;
  if (pollTimer) clearInterval(pollTimer);
  const all = Array.from(sessions.values());
  sessions.clear();
  await Promise.allSettled(all.map((s) => s.teardown()));
  writeStatus({ state: "stopped", attachedTargets: 0 });
  process.exit(0);
}

process.on("SIGTERM", shutdown);
process.on("SIGINT", shutdown);

const cfg = loadConfig();
writeStatus({ state: "starting", cdpAddress: `${cfg.cdpHost}:${cfg.cdpPort}`, attachedTargets: 0 });
pollOnce();
pollTimer = setInterval(pollOnce, cfg.pollIntervalMs);
