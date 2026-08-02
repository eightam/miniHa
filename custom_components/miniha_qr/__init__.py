"""miniHA Setup QR — generate miniHA setup codes from inside Home Assistant."""

from __future__ import annotations

import logging
from pathlib import Path

from homeassistant.components.frontend import (
    async_register_built_in_panel,
    async_remove_panel,
)
from homeassistant.components.http import StaticPathConfig
from homeassistant.config_entries import ConfigEntry
from homeassistant.core import HomeAssistant
from homeassistant.helpers import config_validation as cv
from homeassistant.helpers.typing import ConfigType

from .const import (
    DOMAIN,
    PANEL_ICON,
    PANEL_TITLE,
    PANEL_URL_PATH,
    STATIC_URL_PATH,
    VERSION,
)
from .websocket_api import async_register_websocket_commands

_LOGGER = logging.getLogger(__name__)

_ROUTES_REGISTERED = f"{DOMAIN}_routes_registered"

CONFIG_SCHEMA = cv.config_entry_only_config_schema(DOMAIN)


async def async_setup(hass: HomeAssistant, config: ConfigType) -> bool:
    """Set up the integration; the panel itself is created per config entry."""
    return True


async def async_setup_entry(hass: HomeAssistant, entry: ConfigEntry) -> bool:
    """Serve the panel bundle and register the sidebar panel."""
    # Static routes and websocket commands survive an unload, so reloading the
    # entry must not register them a second time.
    if not hass.data.get(_ROUTES_REGISTERED):
        await hass.http.async_register_static_paths(
            [
                StaticPathConfig(
                    STATIC_URL_PATH,
                    str(Path(__file__).parent / "frontend"),
                    # The bundle is versioned via a query string instead, so an
                    # update takes effect without asking users to clear caches.
                    False,
                )
            ]
        )
        async_register_websocket_commands(hass)
        hass.data[_ROUTES_REGISTERED] = True

    async_register_built_in_panel(
        hass,
        component_name="custom",
        sidebar_title=PANEL_TITLE,
        sidebar_icon=PANEL_ICON,
        frontend_url_path=PANEL_URL_PATH,
        # Setup codes carry credentials for the whole instance.
        require_admin=True,
        config={
            "_panel_custom": {
                "name": "miniha-qr-panel",
                "embed_iframe": False,
                "trust_external": False,
                "module_url": f"{STATIC_URL_PATH}/miniha-qr-panel.js?v={VERSION}",
            }
        },
    )
    _LOGGER.debug("miniHA Setup QR panel registered at /%s", PANEL_URL_PATH)
    return True


async def async_unload_entry(hass: HomeAssistant, entry: ConfigEntry) -> bool:
    """Remove the sidebar panel."""
    async_remove_panel(hass, PANEL_URL_PATH)
    return True
