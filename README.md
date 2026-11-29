# Eleven Snap

Windows 11 style **Snap Layouts** and **Snap Assist** for KDE Plasma 6, built as a KWin script. Tested on CachyOS with Plasma 6 on Wayland.

![Eleven Snap demo: drag to the top, pick a zone, then pick a window for the other half](docs/demo.gif)

| Snap Layouts: drag a window to the top | Snap Assist: fill the empty zones |
|---|---|
| ![Layout strip while dragging](docs/snap-layouts.png) | ![Snap Assist showing other windows](docs/snap-assist.png) |

| Edge snap: drag a window to the side |
|---|
| ![Edge snap preview](docs/edge-snap.png) |

The first layout in the strip, with the accent frame, is the custom tiling layout from KDE's tiling editor (Meta+T).
The images are mock-ups of the Breeze Dark desktop, drawn to match the script's real colours and sizes.

## Features

- **Edge snapping**: drag a window to the left or right edge to snap it to that half, or to a corner for a quarter. A preview shows where it will land.
- **Snap Layouts strip**: drag a window to the top edge and a strip of layouts slides down. Release over any zone to snap the window there.
- **Snap Assist**: after a snap, the empty zones fill one at a time with live thumbnails of your other windows, centred in the zone. Click one to place it. Press Esc or click empty space to skip.
- **Your KDE layout**: the custom tiling layout you draw in KDE's tiling editor (Meta+T) shows first in the strip, with an accent frame. Windows dropped into it become real KDE tiles, so neighbouring tiles resize together.
- **Meta+Z**: opens the layouts for the active window without dragging. You can rebind it under System Settings › Shortcuts › KWin.
- **Size restore**: drag a snapped window out of its zone and it goes back to its old size.

## Install

```bash
git clone https://github.com/flesheatingbug/elevensnap.git
cd elevensnap
./install.sh
```

The installer enables the script and offers to turn off Plasma's built-in drag-to-edge tiling and maximize, because they clash with this script. You can also change those yourself under System Settings › Screen Edges.

To update, run `git pull && ./install.sh`.

## Uninstall

1. Unload the script and remove it:

   ```bash
   dbus-send --session --print-reply --dest=org.kde.KWin /Scripting org.kde.kwin.Scripting.unloadScript string:elevensnap
   kpackagetool6 --type=KWin/Script --remove elevensnap
   kwriteconfig6 --file kwinrc --group Plugins --key elevensnapEnabled --delete
   ```

2. If you let the installer turn off Plasma's built-in edge tiling and maximize, turn them back on:

   ```bash
   kwriteconfig6 --file kwinrc --group Windows --key ElectricBorderMaximize true
   kwriteconfig6 --file kwinrc --group Windows --key ElectricBorderTiling true
   ```

   You can also re-tick them under System Settings › Screen Edges.

3. Reload KWin so the changes take effect:

   ```bash
   dbus-send --session --print-reply --dest=org.kde.KWin /KWin org.kde.KWin.reconfigure
   ```

4. Optional: the Meta+Z shortcut may still be listed under System Settings › Shortcuts › KWin. Select "Eleven Snap: Show snap layouts for the active window" there and remove it, or log out and back in.

Then you can delete the cloned `elevensnap` folder.

## Configuration

Edit `contents/ui/layouts.js`, then run `./install.sh` again.

| Setting | Default | What it does |
|---|---|---|
| `layouts` | 6 layouts | Zones as `[x, y, width, height]` fractions of the screen |
| `edges` | halves and quarters | Which layout and zone each edge or corner snaps to |
| `gap` | `6` | Pixels around snapped windows |
| `assistEnabled` | `true` | Show Snap Assist after a snap |
| `restoreSize` | `true` | Restore the old size when a snapped window is dragged out |
| `useKdeLayout` | `true` | Add your Meta+T layout to the strip |
| `kdeLayoutFirst` | `true` | Show the KDE layout first (`false` shows it last) |
| `kdeTilesNative` | `true` | Snap into real KDE tiles rather than plain geometry |

## Notes

- Shift+drag stays as KDE's own custom tiling. KWin hardcodes Shift for this and scripts can't override it ([KDE bug 466269](https://bugs.kde.org/show_bug.cgi?id=466269)).
- To see the script's log messages: `journalctl --user -f | grep -i elevensnap`

## License

GPL-3.0-or-later
