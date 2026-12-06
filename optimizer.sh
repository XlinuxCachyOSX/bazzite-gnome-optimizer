#!/usr/bin/env bash
# bazzite-gnome-optimizer
# Ottimizzazioni gaming per Bazzite (Fedora Atomic) con GNOME.
# Opera solo su impostazioni utente: niente file di sistema (tranne con --system).
set -euo pipefail

APP="bazzite-gnome-optimizer"
CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/$APP"
BACKUP="$CONF_DIR/gsettings.backup"
STATE_UNITS="$CONF_DIR/state.units"
STATE_POWER="$CONF_DIR/state.power"
ENV_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/environment.d/90-$APP.conf"
ENV_BACKUP="$CONF_DIR/environment.d.orig"
SYSCTL_FILE="/etc/sysctl.d/99-$APP.conf"
SYSCTL_BACKUP="$CONF_DIR/swappiness.prev"

# schema | chiave | valore obiettivo | descrizione
KEYS=(
  "org.gnome.desktop.interface|enable-animations|false|animazioni GNOME disattivate"
  "org.gnome.desktop.interface|enable-hot-corners|false|angoli caldi disattivati"
  "org.gnome.settings-daemon.plugins.power|power-saver-profile-on-low-battery|false|nessun throttle a bassa batteria"
)

info() { printf '  %s\n' "$*"; }
warn() { printf '  ! %s\n' "$*"; }
step() { printf '\n%s\n' "$*"; }
ok()   { printf '\n%s\n' "$*"; }

# ---------------------------------------------------------------- gsettings

backup_key() {
  local schema="$1" key="$2" value
  [ -f "$BACKUP" ] || : > "$BACKUP"
  if grep -qF "$schema|$key|" "$BACKUP"; then return 0; fi
  value="$(gsettings get "$schema" "$key" 2>/dev/null || true)"
  [ -n "$value" ] || return 0
  printf '%s|%s|%s\n' "$schema" "$key" "$value" >> "$BACKUP"
  return 0
}

set_key() {
  local schema="$1" key="$2" value="$3" desc="$4" current
  if ! gsettings get "$schema" "$key" >/dev/null 2>&1; then
    warn "$desc: chiave non disponibile su questo sistema"
    return 0
  fi
  backup_key "$schema" "$key"
  current="$(gsettings get "$schema" "$key" 2>/dev/null || echo "")"
  if [ "$current" = "$value" ]; then
    info "= $desc (già così)"
  elif gsettings set "$schema" "$key" "$value" 2>/dev/null; then
    info "+ $desc"
  else
    warn "$desc: impossibile impostare il valore"
  fi
  return 0
}

# ------------------------------------------------------- unità systemd --user

mask_unit() {
  local unit="$1" desc="$2" state
  if ! systemctl --user cat "$unit" >/dev/null 2>&1; then
    info "- $desc: unità non presente (saltata)"
    return 0
  fi
  state="$(systemctl --user is-enabled "$unit" 2>/dev/null || true)"
  if [ "$state" = "masked" ]; then
    info "= $desc (già mascherata)"
    return 0
  fi
  systemctl --user stop "$unit" >/dev/null 2>&1 || true
  if systemctl --user mask "$unit" >/dev/null 2>&1; then
    grep -qxF "$unit" "$STATE_UNITS" 2>/dev/null || printf '%s\n' "$unit" >> "$STATE_UNITS"
    info "+ $desc"
  else
    warn "$desc: mascheramento non riuscito"
  fi
  return 0
}

# -------------------------------------------------------------- alimentazione

apply_power() {
  if ! command -v powerprofilesctl >/dev/null 2>&1; then
    info "- profilo di potenza: powerprofilesctl non installato (saltato)"
    return 0
  fi
  local current
  current="$(powerprofilesctl get 2>/dev/null || echo "")"
  if [ -z "$current" ]; then
    info "- profilo di potenza: daemon non attivo (saltato)"
    return 0
  fi
  if [ "$current" = "performance" ]; then
    info "= profilo di potenza: performance (già così)"
    return 0
  fi
  [ -f "$STATE_POWER" ] || printf '%s\n' "$current" > "$STATE_POWER"
  if powerprofilesctl set performance 2>/dev/null; then
    info "+ profilo di potenza: performance (prima: $current)"
  else
    warn "profilo performance non disponibile su questo hardware"
    rm -f "$STATE_POWER"
  fi
  return 0
}

# ------------------------------------------------------- variabili d'ambiente

apply_env() {
  local vars=("WINE_FULLSCREEN_FSR=1" "WINE_FULLSCREEN_FSR_STRENGTH=5")
  if command -v mangohud >/dev/null 2>&1; then
    vars+=("MANGOHUD=1")
  else
    info "- MangoHud non installato: overlay non abilitato"
  fi
  mkdir -p "$(dirname "$ENV_FILE")"
  if [ -f "$ENV_FILE" ] && [ ! -f "$ENV_BACKUP" ]; then
    cp -p "$ENV_FILE" "$ENV_BACKUP"
  fi
  {
    printf '# Generato da %s — ripristino: bazzite-optimizer restore\n' "$APP"
    printf '%s\n' "${vars[@]}"
  } > "$ENV_FILE"
  info "+ variabili per Proton/Wine e MangoHud scritte in ${ENV_FILE/#$HOME/\~}"
  return 0
}

# ------------------------------------------------- ottimizzazioni di sistema

apply_system() {
  local prev
  if [ "$(sysctl -n vm.swappiness 2>/dev/null || echo "?")" = "10" ] && [ -f "$SYSCTL_FILE" ]; then
    info "= vm.swappiness=10 (già così)"
    return 0
  fi
  if [ ! -f "$SYSCTL_BACKUP" ]; then
    sysctl -n vm.swappiness 2>/dev/null > "$SYSCTL_BACKUP" || true
  fi
  if printf 'vm.swappiness=10\n' | sudo tee "$SYSCTL_FILE" >/dev/null \
     && sudo sysctl -w vm.swappiness=10 >/dev/null 2>&1; then
    info "+ vm.swappiness=10 (meno swap, più RAM libera per i giochi)"
  else
    warn "impossibile applicare vm.swappiness"
  fi
  return 0
}

# ------------------------------------------------------------------ comandi

apply() {
  local with_system="${1:-}"
  mkdir -p "$CONF_DIR"

  step "--- Interfaccia GNOME ---"
  local line schema key target desc
  for line in "${KEYS[@]}"; do
    IFS='|' read -r schema key target desc <<< "$line"
    set_key "$schema" "$key" "$target" "$desc"
  done

  step "--- Attività in background ---"
  mask_unit "tracker-miner-fs-3.service" "indicizzazione file (Tracker)"
  mask_unit "tracker-extract-3.service" "estrazione metadati (Tracker)"
  mask_unit "tracker-writeback-3.service" "scrittura metadati (Tracker)"

  step "--- Alimentazione ---"
  apply_power

  step "--- Variabili d'ambiente (effetto al prossimo login) ---"
  apply_env

  if [ "$with_system" = "--system" ]; then
    step "--- Sistema (richiede password) ---"
    apply_system
  fi

  ok "Fatto. Eseguire il logout perché le variabili d'ambiente abbiano effetto.
     Ripristino in qualsiasi momento con:  bazzite-optimizer restore"
}

restore() {
  step "--- Ripristino impostazioni GNOME ---"
  if [ -f "$BACKUP" ]; then
    local n=0
    while IFS='|' read -r schema key value; do
      [ -n "$schema" ] || continue
      if gsettings set "$schema" "$key" "$value" 2>/dev/null; then
        n=$((n + 1))
      else
        warn "impossibile ripristinare $key"
      fi
    done < "$BACKUP"
    info "$n impostazioni ripristinate ai valori originali"
  else
    info "- nessun backup trovato"
  fi

  step "--- Ripristino unità di background ---"
  if [ -f "$STATE_UNITS" ]; then
    local unit
    while read -r unit; do
      [ -n "$unit" ] || continue
      systemctl --user unmask "$unit" >/dev/null 2>&1 || true
      systemctl --user reset-failed "$unit" >/dev/null 2>&1 || true
      info "+ unità $unit ripristinata"
    done < "$STATE_UNITS"
  else
    info "- nessuna unità mascherata"
  fi

  step "--- Ripristino profilo di potenza ---"
  if [ -f "$STATE_POWER" ]; then
    if command -v powerprofilesctl >/dev/null 2>&1; then
      powerprofilesctl set "$(cat "$STATE_POWER")" >/dev/null 2>&1 || true
      info "+ profilo di potenza riportato a $(cat "$STATE_POWER")"
    fi
    rm -f "$STATE_POWER"
  else
    info "- nessun profilo salvato"
  fi

  step "--- Rimozione variabili d'ambiente ---"
  if [ -f "$ENV_BACKUP" ]; then
    mv -f "$ENV_BACKUP" "$ENV_FILE"
    info "+ file originale delle variabili ripristinato"
  elif [ -f "$ENV_FILE" ]; then
    rm -f "$ENV_FILE"
    info "+ file delle variabili rimosso"
  else
    info "- nessun file presente"
  fi

  step "--- Ripristino di sistema ---"
  if [ -f "$SYSCTL_FILE" ]; then
    if sudo rm -f "$SYSCTL_FILE"; then
      local prev
      prev="$(cat "$SYSCTL_BACKUP" 2>/dev/null || echo 60)"
      sudo sysctl -w "vm.swappiness=$prev" >/dev/null 2>&1 || true
      info "+ vm.swappiness riportato a $prev"
    else
      warn "impossibile rimuovere $SYSCTL_FILE"
    fi
  else
    info "- nessuna modifica di sistema"
  fi

  rm -f "$CONF_DIR/state.units" "$CONF_DIR/state.power"
  ok "Ripristino completato. Eseguire il logout per tornare ai valori originali delle variabili d'ambiente."
}

status() {
  echo "=== Stato attuale ==="
  local line schema key target desc current mark
  for line in "${KEYS[@]}"; do
    IFS='|' read -r schema key target desc <<< "$line"
    current="$(gsettings get "$schema" "$key" 2>/dev/null || echo "n/d")"
    if [ "$current" = "$target" ]; then mark="OK"; else mark="--"; fi
    printf '  [%s] %-44s %s\n' "$mark" "$desc" "$current"
  done

  echo
  echo "=== Unità in background mascherate ==="
  if [ -f "$STATE_UNITS" ] && [ -s "$STATE_UNITS" ]; then
    while read -r line; do [ -n "$line" ] && info "$line"; done < "$STATE_UNITS"
  else
    info "- nessuna"
  fi

  echo
  echo "=== Profilo di potenza ==="
  if command -v powerprofilesctl >/dev/null 2>&1; then
    info "$(powerprofilesctl get 2>/dev/null || echo 'non disponibile')"
  else
    info "- powerprofilesctl non installato"
  fi

  echo
  echo "=== Variabili d'ambiente ==="
  if [ -f "$ENV_FILE" ]; then
    grep -v '^#' "$ENV_FILE" | while read -r line; do [ -n "$line" ] && info "$line"; done
  else
    info "- non applicate"
  fi

  echo
  echo "=== Sistema ==="
  info "vm.swappiness = $(sysctl -n vm.swappiness 2>/dev/null || echo '?')"
  if command -v fstrim >/dev/null 2>&1; then
    info "fstrim.timer = $(systemctl is-enabled fstrim.timer 2>/dev/null || echo '?')"
  fi
  command -v mangohud >/dev/null 2>&1 && info "MangoHud: installato" || info "MangoHud: assente"
  if command -v gamemoderun >/dev/null 2>&1; then
    info "GameMode: installato (usare 'gamemoderun %command%' nelle opzioni di avvio)"
  else
    info "GameMode: assente"
  fi
  return 0
}

usage() {
  cat << EOF
bazzite-gnome-optimizer — ottimizzazioni gaming per Bazzite (GNOME)

Uso: bazzite-optimizer [comando]

  apply [--system]   applica le ottimizzazioni (--system: anche vm.swappiness, con sudo)
  restore            ripristina tutto ai valori originali
  status             mostra lo stato attuale
  menu              menu grafico (zenity) o da terminale
  help              mostra questo aiuto
EOF
}

menu() {
  if command -v zenity >/dev/null 2>&1 && { [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; }; then
    local choice
    choice="$(zenity --list --radiolist \
      --title="Bazzite GNOME Optimizer" \
      --text="Scegli un'operazione:" \
      --width=560 --height=300 \
      --column=" " --column="ID" --column="Operazione" --column="Descrizione" \
      --hide-column=2 --print-column=2 \
      TRUE  "apply"         "Applica le ottimizzazioni"          "Solo impostazioni utente, subito reversibili" \
      FALSE "apply-system"  "Applica + sistema (root)"           "Aggiunge vm.swappiness=10, chiede la password" \
      FALSE "restore"       "Ripristina tutto"                   "Torna ai valori originali" \
      FALSE "status"        "Mostra lo stato attuale"            "Legge le impostazioni senza modificarle")" || exit 0
    case "$choice" in
      apply)        apply ;;
      apply-system) apply --system ;;
      restore)      restore ;;
      status)       status ;;
      *) exit 0 ;;
    esac
  elif [ -t 0 ]; then
    local opt
    select opt in \
      "Applica le ottimizzazioni" \
      "Applica + ottimizzazioni di sistema (root)" \
      "Ripristina tutto ai valori originali" \
      "Mostra lo stato attuale" \
      "Esci"; do
      case "${REPLY:-}" in
        1) apply; break ;;
        2) apply --system; break ;;
        3) restore; break ;;
        4) status; break ;;
        5) break ;;
        *) echo "scelta non valida" ;;
      esac
    done
  else
    echo "zenity non disponibile ed nessun terminale: eseguire 'bazzite-optimizer apply' da un terminale."
    exit 1
  fi
}

case "${1:-menu}" in
  apply)            apply "${2:-}" ;;
  restore|uninstall) restore ;;
  status|stato)     status ;;
  menu)             menu ;;
  help|-h|--help)   usage ;;
  *) echo "comando sconosciuto: $1"; usage; exit 1 ;;
esac
