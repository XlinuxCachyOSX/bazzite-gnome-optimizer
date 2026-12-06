#!/usr/bin/env bash
# Installa bazzite-gnome-optimizer come comando utente + launcher GNOME.
set -euo pipefail
cd "$(dirname "$0")"

BIN_DIR="$HOME/.local/bin"
APP_DIR="$HOME/.local/share/applications"
DESKTOP="$APP_DIR/bazzite-gnome-optimizer.desktop"

mkdir -p "$BIN_DIR" "$APP_DIR"
install -m 755 optimizer.sh "$BIN_DIR/bazzite-optimizer"

cat > "$DESKTOP" << 'EOF'
[Desktop Entry]
Type=Application
Name=Bazzite GNOME Optimizer
GenericName=Gaming Optimizer
Comment=Ottimizzazioni gaming per Bazzite (GNOME)
Exec=bazzite-optimizer menu
Icon=utilities-system-monitor
Terminal=false
Categories=Settings;System;
StartupNotify=false
EOF

command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APP_DIR" 2>/dev/null || true

echo "Installato: $BIN_DIR/bazzite-optimizer"
echo "Launcher:   $DESKTOP"
echo
echo "Prossimi passi:"
echo "  bazzite-optimizer status    # controlla lo stato (non modifica nulla)"
echo "  bazzite-optimizer apply     # applica le ottimizzazioni"
echo "  bazzite-optimizer restore   # torna ai valori originali"

if [ "${1:-}" = "--no-menu" ]; then
  exit 0
fi
echo
exec bazzite-optimizer menu
