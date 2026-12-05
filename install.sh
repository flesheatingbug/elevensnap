#!/usr/bin/env bash
# Eleven Snap installer
#   ./install.sh              install (or reinstall) from this folder
#   ./install.sh --update     non-interactive reinstall, used by the updater
#   ./install.sh --uninstall  remove everything
# One-liner from GitHub (no clone needed):
#   curl -fsSL https://raw.githubusercontent.com/flesheatingbug/elevensnap/main/install.sh | bash
set -euo pipefail
ID=elevensnap
REPO=flesheatingbug/elevensnap
MODE=install
for a in "$@"; do
    case "$a" in
        --update) MODE=update ;;
        --uninstall) MODE=uninstall ;;
        -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    esac
done

SRC="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || pwd)"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
BIN="$HOME/.local/bin"
APPS="$DATA/applications"
ICONS="$DATA/icons/hicolor/scalable/apps"
UNITS="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"

reload_kwin() {
    dbus-send --session --print-reply --dest=org.kde.KWin /Scripting \
        org.kde.kwin.Scripting.unloadScript string:"$ID" >/dev/null 2>&1 || true
    dbus-send --session --print-reply --dest=org.kde.KWin /KWin org.kde.KWin.reconfigure >/dev/null 2>&1 || true
}

ask() {  # ask "question" default(Y/N)
    local def="$1" q="$2" a=""
    if (exec </dev/tty) 2>/dev/null; then read -rp "$q " a </dev/tty || true; fi
    a="${a:-$def}"
    [[ "$a" =~ ^[Yy] ]]
}

# ---------------------------------------------------------------- uninstall
if [[ "$MODE" == uninstall ]]; then
    systemctl --user disable --now "$ID-update.timer" >/dev/null 2>&1 || true
    rm -f "$UNITS/$ID-update.timer" "$UNITS/$ID-update.service"
    systemctl --user daemon-reload >/dev/null 2>&1 || true
    dbus-send --session --print-reply --dest=org.kde.KWin /Scripting \
        org.kde.kwin.Scripting.unloadScript string:"$ID" >/dev/null 2>&1 || true
    kpackagetool6 --type=KWin/Script --remove "$ID" >/dev/null 2>&1 || true
    kwriteconfig6 --file kwinrc --group Plugins --key "${ID}Enabled" --delete
    rm -f "$BIN/$ID-update" "$APPS/$ID.desktop" "$ICONS/$ID.svg"
    if ask Y "Turn Plasma's built-in edge tiling and maximize back on? [Y/n]"; then
        kwriteconfig6 --file kwinrc --group Windows --key ElectricBorderMaximize true
        kwriteconfig6 --file kwinrc --group Windows --key ElectricBorderTiling true
    fi
    if ask N "Also delete your Eleven Snap settings? [y/N]"; then
        for k in EdgeSnap TopStrip Gap EdgeThreshold CornerSize AssistEnabled RestoreSize \
                 UseKdeLayout KdeLayoutFirst KdeTilesNative EdgeLeft EdgeRight EdgeTopLeft \
                 EdgeTopRight EdgeBottomLeft EdgeBottomRight LayoutsJson AutoUpdate; do
            kwriteconfig6 --file kwinrc --group "Script-$ID" --key "$k" --delete
        done
    fi
    kbuildsycoca6 >/dev/null 2>&1 || true
    dbus-send --session --print-reply --dest=org.kde.KWin /KWin org.kde.KWin.reconfigure >/dev/null 2>&1 || true
    echo "Eleven Snap removed. The Meta+Z entry disappears from Shortcuts after you next log in."
    exit 0
fi

# ------------------------------------------- bootstrap when run via curl | bash
if [[ ! -f "$SRC/package/metadata.json" ]]; then
    tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
    tag=$(curl -fsSL "https://api.github.com/repos/$REPO/tags?per_page=100" \
          | grep -oP '"name":\s*"\Kv[0-9][0-9.]*' | sort -V | tail -1 || true)
    if [[ -n "$tag" ]]; then ref="tags/$tag"; else ref="heads/main"; fi
    url="https://github.com/$REPO/archive/refs/$ref.tar.gz"
    echo "Downloading Eleven Snap ${tag:-(main)}..."
    curl -fsSL "$url" | tar xz -C "$tmp"
    exec bash "$(find "$tmp" -mindepth 1 -maxdepth 1 -type d | head -1)/install.sh" "$@"
fi

# ---------------------------------------------------------------- install
cd "$SRC"
was_installed=0
if kpackagetool6 --type=KWin/Script --show "$ID" >/dev/null 2>&1; then
    was_installed=1
    kpackagetool6 --type=KWin/Script --upgrade package >/dev/null
else
    kpackagetool6 --type=KWin/Script --install package >/dev/null
fi
kwriteconfig6 --file kwinrc --group Plugins --key "${ID}Enabled" true

mkdir -p "$BIN" "$APPS" "$ICONS" "$UNITS"
install -m 755 tools/elevensnap-update "$BIN/$ID-update"
install -m 644 tools/elevensnap.svg "$ICONS/$ID.svg"
sed "s|@BIN@|$BIN|g" tools/elevensnap.desktop.in > "$APPS/$ID.desktop"
install -m 644 tools/elevensnap-update.service tools/elevensnap-update.timer "$UNITS/"
systemctl --user daemon-reload >/dev/null 2>&1 || true
systemctl --user enable --now "$ID-update.timer" >/dev/null 2>&1 || true
kbuildsycoca6 >/dev/null 2>&1 || true

if [[ "$MODE" == install ]]; then
    if ask Y "Turn off Plasma's built-in edge tiling/maximize (avoids conflicts)? [Y/n]"; then
        kwriteconfig6 --file kwinrc --group Windows --key ElectricBorderMaximize false
        kwriteconfig6 --file kwinrc --group Windows --key ElectricBorderTiling false
    fi
fi

reload_kwin
ver=$(grep -oP '"Version":\s*"\K[^"]+' package/metadata.json)
echo "Eleven Snap v$ver installed."
if [[ "$was_installed" == 1 ]]; then
    echo "If you're updating: log out and back in to finish. KWin keeps running the old version until then."
fi
if [[ "$MODE" == install ]]; then
    echo "Settings: open \"Eleven Snap\" from your app menu (KWin Scripts › Eleven Snap › configure)."
    echo "Updates:  checked daily (turn off in settings), or run: elevensnap-update"
fi
