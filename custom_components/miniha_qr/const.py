"""Constants for the miniHA Setup QR integration."""

DOMAIN = "miniha_qr"

# Kept in sync with the "version" field in manifest.json; also used to bust the
# browser cache of the panel bundle after an update.
VERSION = "1.0.0"

PANEL_URL_PATH = "miniha-qr"
PANEL_TITLE = "miniHA Setup"
PANEL_ICON = "mdi:qrcode"

STATIC_URL_PATH = "/miniha_qr_static"

STORAGE_KEY = f"{DOMAIN}.settings"
STORAGE_VERSION = 1

# Everything the panel is allowed to persist. Credentials are deliberately not
# in this list: the token, username, password and passphrase never leave the
# browser that generates the code.
SETTINGS_KEYS = (
    "name",
    "local",
    "remote",
    "dashboard",
    "hide_header",
    "hide_sidebar",
    "minimal_theme",
    "prefer",
)
