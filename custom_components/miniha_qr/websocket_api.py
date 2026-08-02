"""Websocket commands backing the miniHA Setup QR panel.

Only non-secret defaults are stored: URLs, dashboard path and display options.
Tokens, passwords and passphrases stay in the browser.
"""

from __future__ import annotations

from typing import Any

import voluptuous as vol

from homeassistant.components import websocket_api
from homeassistant.core import HomeAssistant, callback
from homeassistant.helpers.storage import Store

from .const import DOMAIN, SETTINGS_KEYS, STORAGE_KEY, STORAGE_VERSION

_STORE_CACHE = f"{DOMAIN}_store"

SETTINGS_SCHEMA = vol.Schema(
    {
        vol.Optional("name"): vol.All(str, vol.Length(max=100)),
        vol.Optional("local"): vol.All(str, vol.Length(max=500)),
        vol.Optional("remote"): vol.All(str, vol.Length(max=500)),
        vol.Optional("dashboard"): vol.All(str, vol.Length(max=200)),
        vol.Optional("hide_header"): bool,
        vol.Optional("hide_sidebar"): bool,
        vol.Optional("minimal_theme"): bool,
        vol.Optional("prefer"): vol.In(("auto", "local", "remote")),
    }
)


def _store(hass: HomeAssistant) -> Store:
    """Return the (lazily created) settings store."""
    store: Store | None = hass.data.get(_STORE_CACHE)
    if store is None:
        store = Store(hass, STORAGE_VERSION, STORAGE_KEY)
        hass.data[_STORE_CACHE] = store
    return store


@callback
def async_register_websocket_commands(hass: HomeAssistant) -> None:
    """Register the panel's websocket commands."""
    websocket_api.async_register_command(hass, ws_get_settings)
    websocket_api.async_register_command(hass, ws_set_settings)


@websocket_api.require_admin
@websocket_api.websocket_command({vol.Required("type"): f"{DOMAIN}/settings/get"})
@websocket_api.async_response
async def ws_get_settings(
    hass: HomeAssistant,
    connection: websocket_api.ActiveConnection,
    msg: dict[str, Any],
) -> None:
    """Return the saved defaults, falling back to this instance's own URLs."""
    stored = await _store(hass).async_load() or {}
    settings = {key: stored[key] for key in SETTINGS_KEYS if key in stored}
    connection.send_result(
        msg["id"],
        {
            "settings": settings,
            "suggested": {
                "local": hass.config.internal_url or "",
                "remote": hass.config.external_url or "",
                "name": hass.config.location_name or "Home",
            },
        },
    )


@websocket_api.require_admin
@websocket_api.websocket_command(
    {
        vol.Required("type"): f"{DOMAIN}/settings/set",
        vol.Required("settings"): SETTINGS_SCHEMA,
    }
)
@websocket_api.async_response
async def ws_set_settings(
    hass: HomeAssistant,
    connection: websocket_api.ActiveConnection,
    msg: dict[str, Any],
) -> None:
    """Persist the defaults shown the next time the panel is opened."""
    settings = {key: value for key, value in msg["settings"].items() if key in SETTINGS_KEYS}
    await _store(hass).async_save(settings)
    connection.send_result(msg["id"], {"settings": settings})
