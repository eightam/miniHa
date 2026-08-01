# miniHA

A minimal iOS companion app for [Home Assistant](https://www.home-assistant.io),
built for non-technical users: scan a QR code once, and from then on the app
opens straight into a single, pre-configured dashboard. No login screens, no
sidebar maze, no settings to get lost in.

- **One dashboard.** The app shows exactly one dashboard, defined in the setup
  code. Header and sidebar can be hidden for a clean, kiosk-like view.
- **QR / link setup.** All connection info (URLs, credentials, dashboard,
  display options) is delivered by a custom QR code or a `miniha://` link —
  nothing to type on the phone.
- **Local & remote.** Both a local and a remote URL can be configured; the app
  automatically uses the local one when reachable and falls back to remote.
- **Token or username/password.** Authenticates with a long-lived access token
  (recommended) or runs the Home Assistant login flow with a username and
  password.
- **Flat, minimal design.** The app itself is deliberately plain, and it can
  inject a minimalistic flat theme into the dashboard — following the system's
  light/dark mode.

## Setup payload

The QR code (and the `miniha://` link) carry a JSON object:

```json
{
  "v": 1,
  "name": "Home",
  "local": "http://homeassistant.local:8123",
  "remote": "https://example.ui.nabu.casa",
  "token": "eyJhbGciOi…",
  "dashboard": "/lovelace/home",
  "hide_header": false,
  "hide_sidebar": true,
  "minimal_theme": true
}
```

| Key | Required | Description |
| --- | --- | --- |
| `v` | – | Payload version, currently `1`. |
| `name` | – | Display name of the instance. |
| `local` / `local_url` | at least one URL | Local base URL of the instance. |
| `remote` / `remote_url` | at least one URL | Remote base URL (Nabu Casa, reverse proxy, …). |
| `token` / `api_key` | token **or** user+pass | Long-lived access token. |
| `user` / `username` | token **or** user+pass | Username for the HA login flow. |
| `pass` / `password` | token **or** user+pass | Password for the HA login flow. |
| `dashboard` | – | Dashboard path, e.g. `/lovelace/home`. Empty = default dashboard. |
| `hide_header` | – | Hide the dashboard header (default `false`). |
| `hide_sidebar` | – | Hide the sidebar (default `true`). |
| `minimal_theme` | – | Inject the minimal flat theme (default `true`). |
| `prefer` | – | `auto` (default), `local`, or `remote`. |

The QR code may contain either the raw JSON, or the equivalent link:

```
miniha://setup?c=<base64url(JSON)>
```

The link form also works outside the QR code — sent via AirDrop, iMessage, or
email, tapping it opens miniHA and applies the configuration. Scanning or
opening a new payload simply replaces the current one.

## Generating a setup QR code

Open [`tools/qr-generator.html`](tools/qr-generator.html) in a browser (double
click the file — everything runs locally, credentials never leave the page),
fill in the form, and scan the generated code with miniHA.

Alternatively from the command line:

```bash
pip install qrcode
python3 - <<'EOF'
import base64, json, qrcode
payload = {
    "v": 1,
    "name": "Home",
    "local": "http://homeassistant.local:8123",
    "token": "PASTE-LONG-LIVED-TOKEN",
    "dashboard": "/lovelace/home",
    "hide_sidebar": True,
}
data = base64.urlsafe_b64encode(json.dumps(payload).encode()).decode().rstrip("=")
qrcode.make(f"miniha://setup?c={data}").save("miniha-setup.png")
EOF
```

A long-lived access token is created in Home Assistant under
**Profile → Security → Long-lived access tokens**. Prefer creating a dedicated
user that only has access to what the dashboard needs.

## Building

Open `MiniHA.xcodeproj` in Xcode 16 or newer, select your signing team, and
run on a device or simulator (iOS 16+). There are no external dependencies.

## How it works

- The configuration (including credentials) is stored in the iOS Keychain.
- The dashboard is rendered by the actual Home Assistant frontend in a
  `WKWebView`. Authentication is injected by seeding the frontend's token
  storage before the page loads, so no login screen ever appears.
- With username/password credentials, the app runs the standard Home Assistant
  login flow (`/auth/login_flow` → `/auth/token`) and silently refreshes the
  access token when it expires.
- The minimal theme is applied by overriding Home Assistant's CSS custom
  properties (card radius, shadows, background/text colors) with light/dark
  variants driven by the system appearance. Header/sidebar hiding adjusts the
  frontend's shadow DOM on a best-effort basis and may need updates when the
  Home Assistant frontend changes.

## Limitations

- Accounts with multi-factor authentication cannot use the username/password
  flow — use a long-lived access token instead.
- Self-signed TLS certificates are not trusted; use plain HTTP locally or a
  valid certificate.
- The setup QR code contains credentials in cleartext — treat it like a key to
  your home and only share it with people you trust.
