#!/usr/bin/env bash
# Installs Stigma for this user (~/.local), without root. It is offered
# by "Open with" and becomes nobody's default.
#
#   ./install.sh           a copy of it
#   ./install.sh --here    runs from this checkout (GENOMA=<genoma to run it with>)
set -euo pipefail
cd "$(dirname "$0")"

id=dev.akusen.stigma
bin="$HOME/.local/bin"
data="${XDG_DATA_HOME:-$HOME/.local/share}"
run="${GENOMA:-genoma}"
command -v "$run" >/dev/null || { echo "Stigma needs genoma in PATH."; exit 1; }

if [[ "${1:-}" == --here ]]; then
    dir="$PWD/genoma"
else
    dir="$data/stigma/app"
    rm -rf "$dir"
    mkdir -p "$dir"
    cp -r genoma/. "$dir/"
fi
mkdir -p "$bin"
sed "s|/usr/share/stigma|$dir|; s|\${GENOMA:-genoma}|\${GENOMA:-$run}|" stigma > "$bin/stigma"
chmod 755 "$bin/stigma"
install -Dm644 "$id.desktop" "$data/applications/$id.desktop"
install -Dm644 assets/stigma.svg "$data/icons/hicolor/scalable/apps/$id.svg"
update-desktop-database "$data/applications" 2>/dev/null || true
gtk-update-icon-cache -f -t "$data/icons/hicolor" 2>/dev/null || true
echo "Installed: $bin/stigma"
