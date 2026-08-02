/*
 * miniHA Setup QR — Home Assistant panel.
 *
 * Loaded by panel_custom as an ES module. The payload/crypto/QR logic lives in
 * miniha-setup-core.js, which is shared with tools/qr-generator.html; it and
 * the QR encoder are classic scripts, so they are injected once and read off
 * `window`.
 */

const STATIC_BASE = "/miniha_qr_static";
const SCRIPTS = ["qrcode-generator.js", "miniha-setup-core.js"];

let scriptsPromise = null;

function loadScripts() {
  if (scriptsPromise) {
    return scriptsPromise;
  }
  scriptsPromise = SCRIPTS.reduce(
    (chain, file) =>
      chain.then(
        () =>
          new Promise((resolve, reject) => {
            const src = `${STATIC_BASE}/${file}`;
            const existing = document.head.querySelector(`script[src="${src}"]`);
            if (existing) {
              resolve();
              return;
            }
            const script = document.createElement("script");
            script.src = src;
            script.onload = () => resolve();
            script.onerror = () => reject(new Error(`Failed to load ${file}`));
            document.head.appendChild(script);
          })
      ),
    Promise.resolve()
  );
  return scriptsPromise;
}

const STYLES = `
  :host { display: block; }
  .wrap {
    max-width: 620px; margin: 0 auto; padding: 16px 16px 48px;
    font-family: var(--paper-font-body1_-_font-family, inherit);
    color: var(--primary-text-color);
  }
  ha-card-lite {
    display: block; background: var(--card-background-color, #fff);
    border-radius: var(--ha-card-border-radius, 12px);
    box-shadow: var(--ha-card-box-shadow, none);
    border: 1px solid var(--divider-color, rgba(0,0,0,.12));
    padding: 20px; margin-bottom: 16px;
  }
  h2 { margin: 0 0 4px; font-size: 20px; font-weight: 500; }
  p.sub { margin: 0 0 20px; color: var(--secondary-text-color); font-size: 14px; line-height: 1.45; }
  label { display: block; font-size: 12px; color: var(--secondary-text-color); margin: 16px 0 4px; }
  label:first-child { margin-top: 0; }
  input, select {
    width: 100%; box-sizing: border-box; padding: 10px 12px; font-size: 15px;
    font-family: inherit; color: var(--primary-text-color);
    background: var(--secondary-background-color, #f5f5f5);
    border: 1px solid var(--divider-color, rgba(0,0,0,.12));
    border-radius: 8px; outline: none;
  }
  input:focus, select:focus { border-color: var(--primary-color); }
  .row { display: flex; align-items: center; gap: 10px; margin-top: 14px; }
  .row label { margin: 0; font-size: 15px; color: var(--primary-text-color); }
  .row input[type=checkbox] { width: auto; }
  .inline { display: flex; gap: 8px; align-items: flex-end; }
  .inline input { flex: 1; }
  button {
    padding: 10px 16px; font-size: 15px; font-weight: 500; font-family: inherit;
    color: var(--text-primary-color, #fff); background: var(--primary-color);
    border: none; border-radius: 8px; cursor: pointer; white-space: nowrap;
  }
  button[disabled] { opacity: .5; cursor: default; }
  button.ghost {
    background: none; color: var(--primary-color);
    border: 1px solid var(--divider-color, rgba(0,0,0,.12));
  }
  button.block { width: 100%; margin-top: 20px; }
  .actions { display: flex; gap: 8px; margin-top: 16px; flex-wrap: wrap; }
  .actions button { flex: 1; }
  .qr { display: flex; justify-content: center; padding: 16px; background: #fff; border-radius: 8px; }
  .qr svg { width: 100%; max-width: 320px; height: auto; }
  .link {
    margin-top: 12px; font-family: var(--code-font-family, monospace); font-size: 11px;
    color: var(--secondary-text-color); word-break: break-all; max-height: 96px; overflow: auto;
  }
  .message { margin: 16px 0 0; font-size: 14px; line-height: 1.45; }
  .message.error { color: var(--error-color, #db4437); }
  .message.ok { color: var(--success-color, #43a047); }
  .note { margin: 16px 0 0; font-size: 12px; line-height: 1.5; color: var(--secondary-text-color); }
  .hidden { display: none; }
`;

class MiniHAQRPanel extends HTMLElement {
  constructor() {
    super();
    this.attachShadow({ mode: "open" });
    this._rendered = false;
    this._hass = null;
    this._link = "";
    this._dashboards = [];
  }

  set hass(hass) {
    const first = !this._hass;
    this._hass = hass;
    if (first) {
      this._render();
      this._bootstrap();
    }
  }

  get hass() {
    return this._hass;
  }

  _render() {
    if (this._rendered) {
      return;
    }
    this._rendered = true;
    this.shadowRoot.innerHTML = `
      <style>${STYLES}</style>
      <div class="wrap">
        <ha-card-lite>
          <h2>miniHA setup code</h2>
          <p class="sub">
            Generates the QR code the miniHA app scans once to configure itself.
            Everything is built in this browser — the token never reaches the
            Home Assistant server or anywhere else.
          </p>

          <label for="name">Name</label>
          <input id="name" type="text" placeholder="Home">

          <label for="local">Local URL</label>
          <input id="local" type="text" placeholder="http://homeassistant.local:8123">

          <label for="remote">Remote URL (optional)</label>
          <input id="remote" type="text" placeholder="https://example.ui.nabu.casa">

          <label for="prefer">Preferred URL</label>
          <select id="prefer">
            <option value="auto">Automatic — local when reachable</option>
            <option value="local">Always local</option>
            <option value="remote">Always remote</option>
          </select>

          <label for="authtype">Authentication</label>
          <select id="authtype">
            <option value="token">Long-lived access token (recommended)</option>
            <option value="password">Username &amp; password</option>
          </select>

          <div id="auth-token">
            <label for="token">Access token</label>
            <div class="inline">
              <input id="token" type="password" placeholder="eyJhbGciOi…">
              <button id="mktoken" class="ghost" type="button">Create</button>
            </div>
          </div>
          <div id="auth-password" class="hidden">
            <label for="user">Username</label>
            <input id="user" type="text" autocomplete="off">
            <label for="pass">Password</label>
            <input id="pass" type="password" autocomplete="off">
          </div>

          <label for="dashboard-select">Dashboard</label>
          <select id="dashboard-select"></select>
          <label for="dashboard" class="hidden" id="dashboard-label">Dashboard path</label>
          <input id="dashboard" type="text" class="hidden" placeholder="/lovelace/home">

          <div class="row"><input id="hide_header" type="checkbox"><label for="hide_header">Hide header</label></div>
          <div class="row"><input id="hide_sidebar" type="checkbox" checked><label for="hide_sidebar">Hide sidebar</label></div>
          <div class="row"><input id="minimal_theme" type="checkbox" checked><label for="minimal_theme">Minimal theme</label></div>

          <label for="passphrase">Passphrase (recommended — encrypts the code)</label>
          <input id="passphrase" type="password" autocomplete="off" placeholder="Leave empty for an unencrypted code">

          <button id="generate" class="block" type="button">Generate QR code</button>
          <p id="message" class="message hidden"></p>
        </ha-card-lite>

        <ha-card-lite id="output" class="hidden">
          <div class="qr" id="qr"></div>
          <div class="link" id="link"></div>
          <div class="actions">
            <button id="copy" class="ghost" type="button">Copy link</button>
            <button id="download" class="ghost" type="button">Download PNG</button>
            <button id="save" class="ghost" type="button">Save as defaults</button>
          </div>
          <p class="note">
            Scan this with miniHA, or send the link by AirDrop or message —
            opening it on the phone configures the app just the same.
          </p>
        </ha-card-lite>
      </div>
    `;

    const $ = (id) => this.shadowRoot.getElementById(id);
    $("authtype").addEventListener("change", () => this._syncAuthType());
    $("dashboard-select").addEventListener("change", () => this._syncDashboard());
    $("generate").addEventListener("click", () => this._generate());
    $("copy").addEventListener("click", () => this._copy());
    $("download").addEventListener("click", () => this._download());
    $("save").addEventListener("click", () => this._save());
    $("mktoken").addEventListener("click", () => this._createToken());
  }

  async _bootstrap() {
    loadScripts().catch((err) => this._message(err.message, true));
    await Promise.all([this._loadSettings(), this._loadDashboards()]);
  }

  async _loadSettings() {
    let response = { settings: {}, suggested: {} };
    try {
      response = await this._hass.callWS({ type: "miniha_qr/settings/get" });
    } catch (err) {
      // Falls back to the instance's own URLs below.
    }
    const saved = response.settings || {};
    const suggested = response.suggested || {};
    const $ = (id) => this.shadowRoot.getElementById(id);
    $("name").value = saved.name || suggested.name || "Home";
    $("local").value = saved.local || suggested.local || "";
    $("remote").value = saved.remote || suggested.remote || "";
    $("prefer").value = saved.prefer || "auto";
    $("hide_header").checked = saved.hide_header === true;
    $("hide_sidebar").checked = saved.hide_sidebar !== false;
    $("minimal_theme").checked = saved.minimal_theme !== false;
    this._savedDashboard = saved.dashboard || "";
    $("dashboard").value = this._savedDashboard;
    this._applySavedDashboard();
  }

  async _loadDashboards() {
    const select = this.shadowRoot.getElementById("dashboard-select");
    const options = [{ value: "", label: "Default dashboard" }];
    try {
      this._dashboards = await this._hass.callWS({ type: "lovelace/dashboards/list" });
    } catch (err) {
      this._dashboards = [];
    }
    for (const dashboard of this._dashboards) {
      if (!dashboard.url_path) {
        continue;
      }
      options.push({ value: `/${dashboard.url_path}`, label: dashboard.title || dashboard.url_path });
      const views = await this._loadViews(dashboard.url_path);
      views.forEach((view, index) => {
        const path = view.path === undefined || view.path === null ? index : view.path;
        // Collapsed selects only show the chosen option, so each view carries
        // its dashboard's name rather than relying on indentation.
        options.push({
          value: `/${dashboard.url_path}/${path}`,
          label: `${dashboard.title || dashboard.url_path} → ${view.title || `View ${index + 1}`}`
        });
      });
    }
    options.push({ value: "__custom__", label: "Other — enter a path…" });
    select.innerHTML = options
      .map((option) => `<option value="${option.value}">${option.label}</option>`)
      .join("");
    this._applySavedDashboard();
  }

  async _loadViews(urlPath) {
    try {
      const config = await this._hass.callWS({ type: "lovelace/config", url_path: urlPath });
      return Array.isArray(config && config.views) ? config.views : [];
    } catch (err) {
      // Dashboards in YAML mode or without a stored config: skip the views.
      return [];
    }
  }

  _applySavedDashboard() {
    const select = this.shadowRoot.getElementById("dashboard-select");
    if (!select || !select.options.length) {
      return;
    }
    const wanted = this._savedDashboard || "";
    const match = Array.from(select.options).some((option) => option.value === wanted);
    select.value = match ? wanted : "__custom__";
    this._syncDashboard();
  }

  _syncDashboard() {
    const select = this.shadowRoot.getElementById("dashboard-select");
    const custom = select.value === "__custom__";
    this.shadowRoot.getElementById("dashboard").classList.toggle("hidden", !custom);
    this.shadowRoot.getElementById("dashboard-label").classList.toggle("hidden", !custom);
  }

  _syncAuthType() {
    const token = this.shadowRoot.getElementById("authtype").value === "token";
    this.shadowRoot.getElementById("auth-token").classList.toggle("hidden", !token);
    this.shadowRoot.getElementById("auth-password").classList.toggle("hidden", token);
  }

  _dashboardPath() {
    const select = this.shadowRoot.getElementById("dashboard-select");
    if (select.value === "__custom__") {
      return this.shadowRoot.getElementById("dashboard").value;
    }
    return select.value;
  }

  _values() {
    const $ = (id) => this.shadowRoot.getElementById(id);
    return {
      name: $("name").value,
      local: $("local").value,
      remote: $("remote").value,
      prefer: $("prefer").value,
      authType: $("authtype").value,
      token: $("token").value,
      user: $("user").value,
      pass: $("pass").value,
      dashboard: this._dashboardPath(),
      hideHeader: $("hide_header").checked,
      hideSidebar: $("hide_sidebar").checked,
      minimalTheme: $("minimal_theme").checked,
      passphrase: $("passphrase").value
    };
  }

  _message(text, isError) {
    const box = this.shadowRoot.getElementById("message");
    box.textContent = text || "";
    box.classList.toggle("hidden", !text);
    box.classList.toggle("error", !!isError);
    box.classList.toggle("ok", !!text && !isError);
  }

  async _createToken() {
    const button = this.shadowRoot.getElementById("mktoken");
    button.disabled = true;
    this._message("");
    try {
      // Home Assistant rejects a client name that is already in use, so the
      // instance name gets a short suffix.
      const suffix = Math.random().toString(36).slice(2, 7);
      const token = await this._hass.callWS({
        type: "auth/long_lived_access_token",
        client_name: `miniHA (${this.shadowRoot.getElementById("name").value || "Home"} ${suffix})`,
        lifespan: 3650
      });
      this.shadowRoot.getElementById("token").value = token;
      this.shadowRoot.getElementById("authtype").value = "token";
      this._syncAuthType();
      this._message(
        "Created a long-lived token for your account, valid for 10 years. " +
          "Revoke it any time under Profile → Security.",
        false
      );
    } catch (err) {
      this._message(
        `Could not create a token: ${err && err.message ? err.message : err}. ` +
          "Create one manually under Profile → Security and paste it here.",
        true
      );
    } finally {
      button.disabled = false;
    }
  }

  async _generate() {
    this._message("");
    try {
      await loadScripts();
      const result = await window.MiniHASetup.build(this._values());
      this._link = result.link;
      const info = window.MiniHASetup.renderSetupQR(this.shadowRoot.getElementById("qr"), result);
      this.shadowRoot.getElementById("link").textContent = result.link;
      this.shadowRoot.getElementById("output").classList.remove("hidden");
      if (info.content === "json") {
        this._message(
          "This configuration is too long to fit in a link-style code, so the " +
            "QR carries the raw payload — scan it from miniHA's own scanner, " +
            "not the iOS Camera. Shorter URLs or no passphrase avoid this.",
          true
        );
      }
    } catch (err) {
      this.shadowRoot.getElementById("output").classList.add("hidden");
      this._message(err && err.message ? err.message : String(err), true);
    }
  }

  _copy() {
    if (navigator.clipboard) {
      navigator.clipboard.writeText(this._link);
      this._message("Setup link copied to the clipboard.", false);
    }
  }

  _download() {
    const svg = this.shadowRoot.querySelector("#qr svg");
    if (!svg) {
      return;
    }
    const size = 1024;
    const source = new XMLSerializer().serializeToString(svg);
    const image = new Image();
    image.onload = () => {
      const canvas = document.createElement("canvas");
      canvas.width = size;
      canvas.height = size;
      const context = canvas.getContext("2d");
      context.fillStyle = "#ffffff";
      context.fillRect(0, 0, size, size);
      context.drawImage(image, 0, 0, size, size);
      const anchor = document.createElement("a");
      anchor.href = canvas.toDataURL("image/png");
      anchor.download = "miniha-setup.png";
      anchor.click();
    };
    image.src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(source)}`;
  }

  async _save() {
    try {
      const values = this._values();
      await this._hass.callWS({
        type: "miniha_qr/settings/set",
        settings: {
          name: values.name,
          local: values.local,
          remote: values.remote,
          dashboard: values.dashboard,
          hide_header: values.hideHeader,
          hide_sidebar: values.hideSidebar,
          minimal_theme: values.minimalTheme,
          prefer: values.prefer
        }
      });
      this._savedDashboard = values.dashboard;
      this._message("Saved. These values are prefilled next time — credentials are never stored.", false);
    } catch (err) {
      this._message(`Could not save: ${err && err.message ? err.message : err}`, true);
    }
  }
}

if (!customElements.get("miniha-qr-panel")) {
  customElements.define("miniha-qr-panel", MiniHAQRPanel);
}
