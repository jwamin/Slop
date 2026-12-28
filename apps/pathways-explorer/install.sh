#!/bin/sh
# Installs Pathways Explorer for the current user, with a launcher that
# remembers where your copy of the game is. Run again after moving the game.
#   ./install.sh "/path/to/Pathways Into Darkness.app"
#   ./install.sh --uninstall
set -eu

id=io.github.pathways.Explorer
bin="$HOME/.local/bin/pathways-explorer"
data="${XDG_DATA_HOME:-$HOME/.local/share}"
desktop="$data/applications/$id.desktop"
icon="$data/icons/hicolor/256x256/apps/$id.png"

if [ "${1:-}" = --uninstall ]; then
    rm -f "$bin" "$desktop" "$icon"
    echo "Removed."
    exit 0
fi

[ $# -eq 1 ] || { echo "usage: $0 \"/path/to/Pathways Into Darkness.app\"" >&2; exit 2; }
[ -d "$1/Contents" ] || { echo "$1 is not the game's .app folder" >&2; exit 1; }
app=$(cd "$1" && pwd)
# These would need escaping inside a .desktop Exec line.
case $app in
    *[\"\`\$\\%]*) echo "The path contains a character a launcher cannot hold: $app" >&2; exit 1 ;;
esac

cd "$(dirname "$0")"
cargo build --release -p pid-explorer
install -Dm755 "${CARGO_TARGET_DIR:-target}/release/pid-explorer" "$bin"

# The icon is copied from your copy of the game; it is not part of this project.
mkdir -p "$(dirname "$icon")" "$(dirname "$desktop")"
python3 -I - "$app/Contents/Resources/pidv1.0.icns" "$icon" <<'PY'
import struct, sys
data = open(sys.argv[1], "rb").read()
at = 8
while at + 8 <= len(data):
    kind, size = data[at:at + 4], struct.unpack(">I", data[at + 4:at + 8])[0]
    if kind == b"ic08":  # 256x256 PNG
        open(sys.argv[2], "wb").write(data[at + 8:at + size])
        break
    at += max(size, 8)
else:
    sys.exit("no 256x256 icon in the game's icon file")
PY

cat > "$desktop" <<ENTRY
[Desktop Entry]
Type=Application
Name=Pathways Explorer
Comment=Maps, monsters and dialogue of Pathways Into Darkness
Exec="$bin" "$app"
Icon=$id
Categories=Game;
Terminal=false
ENTRY
update-desktop-database "$data/applications" 2>/dev/null || true
echo "Installed. Look for Pathways Explorer in your applications."
