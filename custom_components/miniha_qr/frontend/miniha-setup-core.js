/*
 * miniHA setup payload core.
 *
 * Builds, encrypts and renders miniHA setup payloads. Loaded as a classic
 * script (so it also works from a file:// URL, where ES modules are blocked)
 * and exposed as `window.MiniHASetup`.
 *
 * Requires qrcode-generator.js to be loaded first for renderQR().
 */
(function (global) {
  "use strict";

  var PAYLOAD_VERSION = 1;
  var PBKDF2_ITERATIONS = 310000;

  function base64url(bytes) {
    var binary = "";
    for (var i = 0; i < bytes.length; i++) {
      binary += String.fromCharCode(bytes[i]);
    }
    return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  }

  function base64urlText(text) {
    return base64url(new TextEncoder().encode(text));
  }

  function trimmed(value) {
    return typeof value === "string" ? value.trim() : "";
  }

  function normalizeURL(value, label) {
    var cleaned = trimmed(value);
    if (!cleaned) {
      return "";
    }
    if (cleaned.indexOf("://") === -1) {
      cleaned = "http://" + cleaned;
    }
    while (cleaned.charAt(cleaned.length - 1) === "/") {
      cleaned = cleaned.slice(0, -1);
    }
    var parsed;
    try {
      parsed = new URL(cleaned);
    } catch (err) {
      throw new Error(label + " is not a valid URL.");
    }
    if (parsed.protocol !== "http:" && parsed.protocol !== "https:") {
      throw new Error(label + " must start with http:// or https://.");
    }
    return cleaned;
  }

  function normalizeDashboard(value) {
    var path = trimmed(value);
    if (!path) {
      return "";
    }
    if (path.charAt(0) !== "/") {
      path = "/" + path;
    }
    while (path.length > 1 && path.charAt(path.length - 1) === "/") {
      path = path.slice(0, -1);
    }
    return path;
  }

  /*
   * Turns raw form values into the payload object the app parses. Throws an
   * Error with a message meant to be shown to the user when something is
   * missing or malformed.
   */
  function buildPayload(values) {
    var payload = { v: PAYLOAD_VERSION, name: trimmed(values.name) || "Home" };

    var local = normalizeURL(values.local, "The local URL");
    var remote = normalizeURL(values.remote, "The remote URL");
    if (!local && !remote) {
      throw new Error("Enter at least one URL — local, remote, or both.");
    }
    if (local) {
      payload.local = local;
    }
    if (remote) {
      payload.remote = remote;
    }

    if (values.authType === "password") {
      if (!trimmed(values.user) || !trimmed(values.pass)) {
        throw new Error("Enter both a username and a password.");
      }
      payload.user = trimmed(values.user);
      payload.pass = trimmed(values.pass);
    } else {
      if (!trimmed(values.token)) {
        throw new Error("Enter a long-lived access token.");
      }
      payload.token = trimmed(values.token);
    }

    var dashboard = normalizeDashboard(values.dashboard);
    if (dashboard) {
      payload.dashboard = dashboard;
    }
    payload.hide_header = !!values.hideHeader;
    payload.hide_sidebar = !!values.hideSidebar;
    payload.minimal_theme = !!values.minimalTheme;
    if (values.prefer && values.prefer !== "auto") {
      payload.prefer = values.prefer;
    }
    return payload;
  }

  /* AES-256-GCM under a PBKDF2-SHA256 key; mirrors SetupCrypto in the app. */
  function encryptPayload(json, passphrase) {
    if (!global.crypto || !global.crypto.subtle) {
      return Promise.reject(
        new Error(
          "This browser exposes no WebCrypto, so the payload cannot be " +
            "encrypted. Open this page over https (or as a local file) and " +
            "try again."
        )
      );
    }
    var encoder = new TextEncoder();
    var salt = global.crypto.getRandomValues(new Uint8Array(16));
    var iv = global.crypto.getRandomValues(new Uint8Array(12));
    return global.crypto.subtle
      .importKey("raw", encoder.encode(passphrase), "PBKDF2", false, ["deriveKey"])
      .then(function (keyMaterial) {
        return global.crypto.subtle.deriveKey(
          { name: "PBKDF2", salt: salt, iterations: PBKDF2_ITERATIONS, hash: "SHA-256" },
          keyMaterial,
          { name: "AES-GCM", length: 256 },
          false,
          ["encrypt"]
        );
      })
      .then(function (key) {
        return global.crypto.subtle.encrypt({ name: "AES-GCM", iv: iv }, key, encoder.encode(json));
      })
      .then(function (ciphertext) {
        return {
          v: PAYLOAD_VERSION,
          enc: "aes-256-gcm",
          kdf: "pbkdf2-sha256",
          iter: PBKDF2_ITERATIONS,
          salt: base64url(salt),
          iv: base64url(iv),
          data: base64url(new Uint8Array(ciphertext))
        };
      });
  }

  function toLink(object) {
    return "miniha://setup?c=" + base64urlText(JSON.stringify(object));
  }

  /*
   * Renders `text` as an SVG QR code into `container`. Error correction is
   * degraded from M to L before giving up, since setup payloads with a long
   * token and a passphrase land close to the format's capacity.
   */
  function renderQR(container, text) {
    if (typeof global.qrcode !== "function") {
      throw new Error(
        "The QR encoder failed to load. Reload the page; if you opened this " +
          "file directly, keep it next to qrcode-generator.js."
      );
    }
    var levels = ["M", "L"];
    var lastError = null;
    for (var i = 0; i < levels.length; i++) {
      try {
        var qr = global.qrcode(0, levels[i]);
        qr.addData(text);
        qr.make();
        container.innerHTML = qr.createSvgTag({ cellSize: 4, margin: 4, scalable: true });
        return { errorCorrection: levels[i], moduleCount: qr.getModuleCount(), length: text.length };
      } catch (err) {
        lastError = err;
      }
    }
    throw new Error(
      "The configuration is too long for a QR code (" +
        text.length +
        " characters). Shorten the URLs or the dashboard path, or share the " +
        "setup link instead of scanning. (" +
        (lastError && lastError.message ? lastError.message : "encoder overflow") +
        ")"
    );
  }

  /*
   * Renders the setup QR, preferring the miniha:// link.
   *
   * The link matters: iOS Camera (and every other generic scanner) deep-links
   * straight into the app from it, while raw JSON makes those scanners offer
   * whatever URL they find inside the payload instead. JSON is a third shorter
   * though, so it is kept as a fallback for payloads that will not fit — those
   * codes only work with miniHA's own scanner.
   */
  function renderSetupQR(container, result) {
    try {
      var info = renderQR(container, result.link);
      info.content = "link";
      return info;
    } catch (linkError) {
      var compact = renderQR(container, result.json);
      compact.content = "json";
      return compact;
    }
  }

  /*
   * Full pipeline: validate, optionally encrypt, and return the shareable
   * miniha:// link plus the compact JSON form of the same payload.
   */
  function build(values) {
    return Promise.resolve()
      .then(function () {
        return buildPayload(values);
      })
      .then(function (payload) {
        var passphrase = values.passphrase || "";
        if (!passphrase) {
          return payload;
        }
        return encryptPayload(JSON.stringify(payload), passphrase);
      })
      .then(function (object) {
        var json = JSON.stringify(object);
        return { object: object, json: json, link: toLink(object) };
      });
  }

  global.MiniHASetup = {
    PAYLOAD_VERSION: PAYLOAD_VERSION,
    buildPayload: buildPayload,
    encryptPayload: encryptPayload,
    normalizeURL: normalizeURL,
    normalizeDashboard: normalizeDashboard,
    toLink: toLink,
    renderQR: renderQR,
    renderSetupQR: renderSetupQR,
    build: build
  };
})(window);
