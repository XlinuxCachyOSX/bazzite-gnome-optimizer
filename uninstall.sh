#!/usr/bin/env bash
# Ripristina le impostazioni originali e rimuove bazzite-gnome-optimizer.
set -euo pipefail
cd "$(dirname "$0")"

if command -v bazzite-optimizer >/dev/null 2>&1; then
  bazzite-optimizer restore
else
  bash optimizer.sh restore
fi

rm -f "$HOME/.local/bin/bazzite-optimizer"
rm -f "$HOME/.local/share/applications/bazzite-gnome-optimizer.desktop"
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true

echo
echo "Disinstallazione completata."
echo "Per rimuovere anche i file di configurazione residui:"
echo "  rm -rf ~/.config/bazzite-gnome-optimizer"
