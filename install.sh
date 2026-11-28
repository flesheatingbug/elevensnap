#!/usr/bin/env bash
# Install / upgrade Eleven Snap and (re)load it in KWin.
set -e
cd "$(dirname "$0")"
ID=elevensnap

if kpackagetool6 --type=KWin/Script --show "$ID" &>/dev/null; then
    kpackagetool6 --type=KWin/Script --upgrade .
else
    kpackagetool6 --type=KWin/Script --install .
fi

kwriteconfig6 --file kwinrc --group Plugins --key "${ID}Enabled" true

read -rp "Turn off Plasma's built-in edge tiling/maximize (avoids conflicts)? [Y/n] " a
if [[ ! "$a" =~ ^[Nn] ]]; then
    kwriteconfig6 --file kwinrc --group Windows --key ElectricBorderMaximize false
    kwriteconfig6 --file kwinrc --group Windows --key ElectricBorderTiling false
fi

# unload the old copy so the new one is picked up, then reconfigure
dbus-send --session --print-reply --dest=org.kde.KWin /Scripting \
    org.kde.kwin.Scripting.unloadScript string:"$ID" >/dev/null 2>&1 || true
dbus-send --session --print-reply --dest=org.kde.KWin /KWin org.kde.KWin.reconfigure >/dev/null

echo "Eleven Snap installed and enabled."
echo "Logs: journalctl --user -f | grep -i elevensnap"
