<p align="center">
  <img src="docs/icon.png" width="112" alt="Eleven Snap icon">
</p>

<h1 align="center">Eleven Snap</h1>

<p align="center"><a href="https://flesheatingbug.github.io/elevensnap/"><b>🌐 Website</b></a></p>

<p align="center">
  Windows 11 style Snap Layouts and Snap Assist for KDE Plasma 6 (CachyOS / Arch), written as a KWin script.
</p>

<p align="center">
  <a href="#install"><b>⬇ Install</b></a>
  ·
  <a href="https://github.com/flesheatingbug/elevensnap/releases">All releases</a>
</p>

<p align="center">
  <img src="docs/screenshot-layouts.png" alt="Dragging a window to the top shows the layout strip and a preview of the zone" width="900">
</p>

<p align="center">
  <img src="docs/screenshot-assist.png" alt="Snap Assist offering the other open windows for the empty zone" width="900">
</p>

## Features

- **Edge snapping**: drag a window to the left or right edge to snap it to that half, or to a corner for a quarter. A preview shows where it will land.
- **Snap Layouts strip**: drag a window to the top edge and a strip of layouts slides down. Release over any zone to snap the window there, or anywhere else along the top to maximize it.
- **Shake to minimize**: grab a window by its title bar and shake it quickly to minimize every other window on the desktop, like Aero Shake on Windows. Shake it again to bring them all back.
- **Snap Assist**: after a snap, the empty zones fill one at a time with live thumbnails of your other windows, centred in the zone. Click one to place it, or close a window you don't need with the × on its preview (or a middle-click). Press Esc or click empty space to skip.
- **Your KDE layout**: the custom tiling layout you draw in KDE's tiling editor (Meta+T) shows first in the strip, with an accent frame. Windows dropped into it become real KDE tiles, so neighbouring tiles resize together.
- **Meta+Z**: opens the layouts for the active window without dragging. You can rebind it under System Settings › Shortcuts › KWin.
- **Size restore**: drag a snapped window out of its zone and it goes back to its old size.
- **Settings and auto-update**: configure everything from System Settings; new versions install themselves from GitHub.

## Install

One line, no clone needed:

```bash
curl -fsSL https://raw.githubusercontent.com/flesheatingbug/elevensnap/main/install.sh | bash
```

Or from a clone:

```bash
git clone https://github.com/flesheatingbug/elevensnap.git
cd elevensnap
./install.sh
```

The installer:

- installs and enables the KWin script
- adds **Eleven Snap** to your app menu, opening its settings, with a **Check for updates** action on right-click
- installs `elevensnap-update` in `~/.local/bin` and a daily systemd user timer that runs it
- offers to turn off Plasma's built-in drag-to-edge tiling and maximize, because they clash with this script

Everything installs for your user only. No root is needed.

## Settings

Open **Eleven Snap** from the app menu, or go to System Settings › Window Management › KWin Scripts and click the configure button next to Eleven Snap. Changes apply when you click Apply.

| Section | What you can change |
|---|---|
| Snapping | Turn edge/corner snapping and the top layout strip on or off; maximize when dropped at the top; layout strip size (Small, Medium, Large); gap around windows; how close to the edge counts; corner size |
| Shake to minimize | Turn shake-to-minimize on or off; sensitivity (Low, Medium, High) |
| Snap Assist | Turn Snap Assist on or off; close windows from their previews (× / middle-click); preview size (Small, Medium, Large, Fill the zone — the default); restore old size when a window is dragged out |
| KDE tiling layout | Show your Meta+T layout in the strip, show it first, snap into real KDE tiles |
| Edge and corner targets | Which `layout,zone` each edge and corner snaps to, counting from 1 in the strip |
| Custom layouts | Replace the built-in layouts with your own JSON, e.g. `[{"name": "Halves", "zones": [[0,0,0.5,1],[0.5,0,0.5,1]]}]` |
| Updates | Daily automatic updates from GitHub, on or off |

The Meta+Z shortcut can be changed under System Settings › Shortcuts › KWin.

## Updates

New versions are published as GitHub releases automatically: when `Version` in `package/metadata.json` changes on `main`, a GitHub Action tags it (`v1.3.1`, `v1.4.0`, ...) and publishes a release. With automatic updates on, the daily timer installs any newer release and shows a notification when it does. To check now:

```bash
elevensnap-update
```

Or right-click **Eleven Snap** in the app menu and choose **Check for updates**.

After an update, **log out and back in**. KWin keeps the old version of a script loaded in memory until it restarts, so new features only appear after your next login.

## Uninstall

From a clone:

```bash
./install.sh --uninstall
```

Without a clone:

```bash
curl -fsSL https://raw.githubusercontent.com/flesheatingbug/elevensnap/main/install.sh | bash -s -- --uninstall
```

This removes the script, the app menu entry, the updater and its timer. It also asks whether to turn Plasma's built-in edge tiling and maximize back on, and whether to delete your Eleven Snap settings. The Meta+Z entry disappears from Shortcuts after your next login.

## Repository layout

| Path | Contents |
|---|---|
| `package/` | The KWin script itself (`metadata.json`, QML, settings dialog) |
| `tools/` | Updater, systemd timer, app menu entry, icon |
| `.github/workflows/release.yml` | Publishes a release whenever the version in `package/metadata.json` changes |
| `install.sh` | Installer, updater backend and uninstaller |

## Notes

- Shift+drag stays as KDE's own custom tiling. KWin hardcodes Shift for this and scripts can't override it ([KDE bug 466269](https://bugs.kde.org/show_bug.cgi?id=466269)).
- To see the script's log messages: `journalctl --user -f | grep -i elevensnap`

## License

GPL-3.0-or-later
