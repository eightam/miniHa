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
- **Codes generated inside Home Assistant.** A HACS-installable panel
  (`custom_components/miniha_qr`) generates the setup codes from your own
  instance: URLs and dashboards are prefilled, the access token is created on
  request, and the values are remembered for next time.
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

### Encrypted payloads

To keep credentials out of the QR code itself, the payload can be wrapped in
an encrypted envelope, protected by a passphrase. When miniHA scans such a
code it asks for the passphrase once, decrypts the payload, and continues as
normal. The envelope replaces the plain JSON above (in the QR code or the
`c=` link parameter alike):

```json
{
  "v": 1,
  "enc": "aes-256-gcm",
  "kdf": "pbkdf2-sha256",
  "iter": 310000,
  "salt": "<base64url, 16 bytes>",
  "iv": "<base64url, 12 bytes>",
  "data": "<base64url ciphertext + GCM tag>"
}
```

The AES-256 key is derived from the passphrase with PBKDF2-SHA256 using
`iter` rounds and `salt`; `data` is the plain payload JSON encrypted with
AES-256-GCM under `iv`, with the 16-byte GCM tag appended. The QR generator
produces this format whenever a passphrase is entered — which is the
recommended way to create setup codes.

## Generating a setup QR code

### From inside Home Assistant (recommended)

The repository doubles as a Home Assistant integration that adds a **miniHA
Setup** panel to the sidebar, so setup codes are generated where the data
already lives — the panel prefills your instance's internal and external URLs,
lists your dashboards and their views in a dropdown, and can create the
long-lived access token for you with one click.

Install it through [HACS](https://hacs.xyz):

1. HACS → ⋮ → **Custom repositories**
2. Repository `https://github.com/eightam/miniHa`, type **Integration**
3. Install **miniHA Setup QR**, then restart Home Assistant
4. Settings → Devices & Services → **Add integration** → *miniHA Setup QR*

**miniHA Setup** then appears in the sidebar for administrators. Fill in the
form, press **Generate QR code**, and scan it with the app. **Save as defaults**
stores the URLs, dashboard and display options for next time — credentials are
never stored and never leave the browser: the payload is built, encrypted and
rendered client-side, and the Home Assistant server only ever sees the
non-secret defaults you explicitly save.

HACS tracks the public repository and offers each new release in its update
list. To have updates install themselves, automate the `update` entity HACS
creates for this repository — look up its exact entity id under **Developer
tools → States**, then:

```yaml
automation:
  - alias: Auto-update miniHA Setup QR
    triggers:
      - trigger: state
        entity_id: update.miniha_setup_qr_update
        to: "on"
    actions:
      - action: update.install
        target:
          entity_id: update.miniha_setup_qr_update
```

### Without Home Assistant

Open [`tools/qr-generator.html`](tools/qr-generator.html) in a browser (double
click the file — everything runs locally, credentials never leave the page),
fill in the form, and scan the generated code with miniHA. Keep the file inside
a checkout of this repository: it loads the QR encoder and the shared payload
code from `custom_components/miniha_qr/frontend/`, so it works offline but not
on its own.

Alternatively from the command line (encrypted; drop the `encrypt` step and
use `payload` directly for an unencrypted code):

```bash
pip install qrcode cryptography
python3 - <<'EOF'
import base64, json, os, qrcode
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.kdf.pbkdf2 import PBKDF2HMAC
from cryptography.hazmat.primitives import hashes

payload = {
    "v": 1,
    "name": "Home",
    "local": "http://homeassistant.local:8123",
    "token": "PASTE-LONG-LIVED-TOKEN",
    "dashboard": "/lovelace/home",
    "hide_sidebar": True,
}
passphrase = "correct horse battery staple"

def b64url(raw: bytes) -> str:
    return base64.urlsafe_b64encode(raw).decode().rstrip("=")

salt, iv, iterations = os.urandom(16), os.urandom(12), 310_000
key = PBKDF2HMAC(hashes.SHA256(), 32, salt, iterations).derive(passphrase.encode())
envelope = {
    "v": 1, "enc": "aes-256-gcm", "kdf": "pbkdf2-sha256", "iter": iterations,
    "salt": b64url(salt), "iv": b64url(iv),
    "data": b64url(AESGCM(key).encrypt(iv, json.dumps(payload).encode(), None)),
}
data = b64url(json.dumps(envelope).encode())
qrcode.make(f"miniha://setup?c={data}").save("miniha-setup.png")
EOF
```

A long-lived access token is created in Home Assistant under
**Profile → Security → Long-lived access tokens**. Prefer creating a dedicated
user that only has access to what the dashboard needs.

## Building

Open `MiniHA.xcodeproj` in Xcode 16 or newer, select your signing team, and
run on a device or simulator (iOS 16+). There are no external dependencies.

When working on this repo with [Claude Code](https://claude.com/claude-code)
on a Mac, the [build-swift-apps](https://github.com/Xopoko/build-swift-apps)
plugin is preconfigured via `.claude/settings.json` — it provides skills for
building, running on the simulator, debugging, and profiling the app (requires
Xcode; accept the plugin prompt on first launch).

## Linting

Swift sources are linted with [SwiftLint](https://github.com/realm/SwiftLint)
(configuration in `.swiftlint.yml`); a GitHub Actions workflow runs it in
strict mode on every pull request. Locally:

```bash
brew install swiftlint
swiftlint lint --strict
```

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
- An **unencrypted** setup QR code contains credentials in cleartext — treat
  it like a key to your home. Prefer passphrase-encrypted codes (the default
  recommendation in the generator); on the device itself, the configuration
  is always stored in the iOS Keychain.
