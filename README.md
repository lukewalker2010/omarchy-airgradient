# AirGradient

A [Quattro](https://github.com/basecamp/omarchy/tree/quattro) shell plugin that
shows live air quality from your [AirGradient](https://www.airgradient.com/)
monitor in the Omarchy bar.

The bar shows a small pill — a color-coded dot plus the current value of your
chosen metric (PM2.5 by default). Click it for a details panel with PM2.5,
PM10, CO₂, TVOC, temperature, and humidity; middle-click refreshes; right-click
opens your [AirGradient dashboard](https://app.airgradient.com/).

Data is polled from the AirGradient **cloud API** every minute, so it works
from any network. The dot and metric colors follow standard exposure bands
(green → yellow → orange → red → purple).

## Install

The plugin is a folder under `~/.config/omarchy/plugins/lgw.airgradient/`.
Enable it and drop it on the bar:

```sh
omarchy plugin enable lgw.airgradient
omarchy bar put lgw.airgradient --section right
```

Saved edits under `~/.config/omarchy/plugins/` hot-reload automatically. Force
a rediscovery with `omarchy-shell shell rescanPlugins` if needed.

## Configure

1. Open [app.airgradient.com](https://app.airgradient.com/) and sign in.
2. Go to **General Settings → Connectivity** and enable **API access**. Copy
   the **API token** it shows you.
3. Open **Locations Administration**. The **location ID** is the number in the
   first column of the table for your monitor.
4. Set the plugin settings either:
   - through the Omarchy plugin settings panel (Setup → Plugins), or
   - directly:

   ```sh
   omarchy bar set lgw.airgradient apiToken <YOUR-API-TOKEN>
   omarchy bar set lgw.airgradient locationId <YOUR-LOCATION-ID>
   ```

Optional settings:

```sh
omarchy bar set lgw.airgradient metric rco2    # bar metric: pm02 (default), pm10, rco2, tvocIndex, atmp, rhum
omarchy bar set lgw.airgradient refreshIntervalSec 120   # poll seconds, min 10
```

The pill appears as soon as both `apiToken` and `locationId` are set and shows
"–" until the first reading arrives. A wrong token or ID shows the API error
on the panel instead of silently failing.

## Security

The plugin runs unsandboxed inside `omarchy-shell`, like every Omarchy plugin.
Your API token is stored in `~/.config/omarchy/shell.json` (0600) and is sent
to `api.airgradient.com` only. It is never logged, but the token is visible in
the `curl` process list for the instant of each request — keep this in mind on
shared machines.

## Files

- `manifest.json` — plugin manifest and settings schema
- `BarWidget.qml` — bar pill + panel lifecycle
- `Panel.qml` — polling, error handling, and the details panel
- `Model.js` — response parsing, formatting, and exposure bands