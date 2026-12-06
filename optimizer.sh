#!/usr/bin/env bash
# bazzite-gnome-optimizer
# Ottimizzazioni gaming per Bazzite (Fedora Atomic) con GNOME.
# Catalogo con rank di pericolo e di beneficio (1-5), applicazione e ripristino
# singoli per voce. Opera su impostazioni utente; solo con voci "Sistema" usa sudo.
set -euo pipefail

APP="bazzite-gnome-optimizer"
CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/$APP"
BACKUP="$CONF_DIR/gsettings.backup"
STATE_UNITS="$CONF_DIR/state.units"
STATE_POWER="$CONF_DIR/state.power"
STATE_ENV="$CONF_DIR/state.env"
STATE_SYSCTL="$CONF_DIR/state.sysctl"
STATE_APPDESK="$CONF_DIR/state.appdesk"
APPVARS_DIR="$CONF_DIR/appvars"
STATE_FLATPAK="$CONF_DIR/state.flatpak"
STATE_WATCH="$CONF_DIR/state.watch"
STATE_BOOST="$CONF_DIR/state.boost"
PROCS_FILE="$CONF_DIR/game-mode.procs"
WATCH_UNIT="$HOME/.config/systemd/user/bazzite-game-mode.service"
WATCH_BIN="$HOME/.local/bin/bazzite-game-mode"
BOOST_HELPER="/etc/bazzite-game-boost-gov"
BOOST_SUDOERS="/etc/sudoers.d/bazzite-game-boost"
ENV_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/environment.d/90-$APP.conf"
SYSCTL_FILE="/etc/sysctl.d/99-$APP.conf"
GOV_FILE="/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor"

# launcher toccati dalle variabili globali (distinti dai launcher per-gioco)
GLOBAL_LAUNCHERS="steam.desktop com.heroicgameslauncher.hgl.desktop heroic.desktop lutris.desktop"

# id | gruppo | nome | pericolo | beneficio | tipo | parametri | descrizione
CATALOG=(
"animations|Interfaccia|Animazioni GNOME disattivate|1|3|gset|org.gnome.desktop.interface enable-animations false|Interfaccia piu reattiva, meno carico GPU/CPU"
"hot-corners|Interfaccia|Angoli caldi disattivati|1|2|gset|org.gnome.desktop.interface enable-hot-corners false|Niente attivazioni accidentali durante i giochi"
"blank-never|Interfaccia|Schermo mai in pausa|2|2|gset|org.gnome.desktop.session idle-delay uint32 0|Lo schermo non si spegne mai: utile per sessioni lunghe"
"lock-off|Interfaccia|Blocco schermo disattivato|3|1|gset|org.gnome.desktop.screensaver lock-enabled false|Niente lock automatico: comodo ma riduce la sicurezza del PC"
"throttle-off|Alimentazione|Nessun throttle a bassa batteria|2|2|gset|org.gnome.settings-daemon.plugins.power power-saver-profile-on-low-battery false|La CPU non viene rallentata quando la batteria e in esaurimento"
"no-suspend-ac|Alimentazione|Nessuna sospensione in corrente|3|2|gset|org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type 'nothing'|Il PC non va mai in sospensione se attaccato alla presa (laptop: resta acceso)"
"power-profile|Alimentazione|Profilo di potenza performance|2|4|power|performance|CPU/GPU a pieno regime (serve power-profiles-daemon)"
"tracker-fs|Background|Indicizzazione file (Tracker)|2|3|unit|tracker-miner-fs-3.service|Stop alla scansione dei file in background: in Files la ricerca diventa piu lenta"
"tracker-extract|Background|Estrazione metadati (Tracker)|2|2|unit|tracker-extract-3.service|Stop all'estrazione di miniature e metadati"
"tracker-writeback|Background|Scrittura metadati (Tracker)|2|1|unit|tracker-writeback-3.service|Stop alla scrittura dei metadati su disco"
"fsr|Giochi|Upscale FSR (Proton/Wine)|1|4|env|WINE_FULLSCREEN_FSR=1;WINE_FULLSCREEN_FSR_STRENGTH=5|Piu FPS: risoluzione interna inferiore scalata a schermo"
"mangohud|Giochi|Overlay MangoHud|2|3|env|MANGOHUD=1|FPS, temperatura e statistiche in sovraimpressione (layer Vulkan: rari conflitti con anti-cheat)"
"no-recent|Pulizia|Cronologia file recenti disattivata|1|1|gset|org.gnome.desktop.privacy remember-recent-files false|Meno I/O, niente elenco dei file recenti"
"trash-auto|Pulizia|Cestino svuotato automaticamente|2|2|gset|org.gnome.desktop.privacy remove-old-trash-files true|Cancella i file nel cestino piu vecchi di 30 giorni"
"swappiness|Sistema|vm.swappiness = 10|3|3|sysctl|vm.swappiness=10|Usa meno swap e piu RAM: con poca RAM libera si rischia l'OOM"
"dirty-ratio|Sistema|vm.dirty_ratio = 10|2|2|sysctl|vm.dirty_ratio=10|Meni picchi di scrittura su disco: meno micro-stutter"
"vfs-cache|Sistema|vm.vfs_cache_pressure = 50|2|2|sysctl|vm.vfs_cache_pressure=50|Tiene piu metadati in cache: meno letture dal disco"
"governor|Sistema|Governo CPU performance|4|3|governor|governor|CPU sempre al massimo: piu calore e consumo (laptop: batteria molto piu veloce)"
"trim|Manutenzione|TRIM immediato sui dischi SSD|1|2|action|trim|Pulisce subito lo spazio libero degli SSD (operazione una tantum)"
"journal|Manutenzione|Journal di sistema pulito|1|2|action|journal|Cancella i log di sistema piu vecchi di 14 giorni (una tantum)"
"sober-hud|Giochi specifici|MangoHud in Sober (Roblox)|1|3|appenv|desktop:sober-mini.desktop,Sober-Mini.desktop@MANGOHUD=1+flatpak:org.vinegarhq.Sober@MANGOHUD=1|FPS e statistiche solo in Roblox, toccando il flatpak e i launcher di Sober"
"heroic-env|Giochi specifici|FSR + MangoHud solo per Heroic/Fortnite|1|4|appenv|desktop:heroic.desktop@WINE_FULLSCREEN_FSR=1;WINE_FULLSCREEN_FSR_STRENGTH=5;MANGOHUD=1|Piu FPS in Fortnite via Heroic: resta attivo anche se togli le variabili globali"
"game-mode|Giochi specifici|Game Mode automatico|2|4|watch||Notifiche e sospensione disattivate SOLO mentre Sober/Heroic/Fortnite girano, con ripristino automatico all'uscita"
"game-boost|Giochi specifici|Boost CPU durante i giochi (serve root)|4|4|boost||Governo performance solo durante i giochi: installa un helper con sudoers, si disattiva da solo uscendo dal gioco"
)

IDS=()
for _line in "${CATALOG[@]}"; do
  IFS='|' read -r _id _ <<< "$_line"
  IDS+=("$_id")
done

# ------------------------------------------------------------------ utilita

info() { printf '  %s\n' "$*"; }
warn() { printf '  ! %s\n' "$*"; }
step() { printf '\n%s\n' "$*"; }
ok()   { printf '\n%s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

# sudo non bloccabile: da terminale chiede la password una volta,
# senza terminale fallisce subito invece di restare in attesa.
# (si guarda anche stdout: con stdin incanalato da un pipe siamo comunque
#  in un terminale, altrimenti 'printf | run_sudo tee' fallirebbe sempre)
run_sudo() {
  if [ -t 0 ] || [ -t 1 ]; then
    sudo -v || return 1
  fi
  sudo -n "$@" 2>/dev/null
}

E_ID=""; E_GROUP=""; E_NAME=""; E_DANGER=""; E_BENEFIT=""; E_TYPE=""; E_PARAMS=""; E_DESC=""

find_entry() {
  local line
  for line in "${CATALOG[@]}"; do
    IFS='|' read -r E_ID E_GROUP E_NAME E_DANGER E_BENEFIT E_TYPE E_PARAMS E_DESC <<< "$line"
    if [ "$E_ID" = "$1" ]; then return 0; fi
  done
  return 1
}

item_applied() {
  local cur pair
  case "$E_TYPE" in
    gset)
      local schema key value
      read -r schema key value <<< "$E_PARAMS"
      cur="$(gsettings get "$schema" "$key" 2>/dev/null || echo "")"
      [ "$cur" = "$value" ] ;;
    unit)
      [ "$(systemctl --user is-enabled "$E_PARAMS" 2>/dev/null || true)" = "masked" ] ;;
    env)
      [ -f "$STATE_ENV" ] || return 1
      local IFS=';'
      for pair in $E_PARAMS; do
        if ! grep -qxF "$E_ID|$pair" "$STATE_ENV" 2>/dev/null; then return 1; fi
      done
      return 0 ;;
    power)
      [ -f "$STATE_POWER" ] ;;
    sysctl)
      [ -f "$STATE_SYSCTL" ] \
        && grep -q "^${E_PARAMS%%=*}|" "$STATE_SYSCTL" 2>/dev/null \
        && [ "$(sysctl -n "${E_PARAMS%%=*}" 2>/dev/null || echo "")" = "${E_PARAMS#*=}" ] ;;
    governor)
      [ -f "$STATE_SYSCTL" ] \
        && grep -q "^scaling_governor|" "$STATE_SYSCTL" 2>/dev/null \
        && [ "$(cat "$GOV_FILE" 2>/dev/null || echo "")" = "performance" ] ;;
    appenv)
      local okd=1 okf=1
      case "$E_PARAMS" in
        *desktop:*) [ -f "$STATE_APPDESK" ] && grep -q "^${E_ID}|desktop|" "$STATE_APPDESK" 2>/dev/null || okd=0 ;;
      esac
      case "$E_PARAMS" in
        *flatpak:*) [ -f "$STATE_FLATPAK" ] && grep -q "^${E_ID}|" "$STATE_FLATPAK" 2>/dev/null || okf=0 ;;
      esac
      [ "$okd" = 1 ] && [ "$okf" = 1 ] ;;
    watch)   [ -f "$STATE_WATCH" ] ;;
    boost)   [ -f "$STATE_BOOST" ] ;;
    *)
      return 1 ;;
  esac
}

# ------------------------------------------------------------------ backup

backup_key() {
  local schema="$1" key="$2" value
  [ -f "$BACKUP" ] || : > "$BACKUP"
  if grep -qF "$schema|$key|" "$BACKUP"; then return 0; fi
  value="$(gsettings get "$schema" "$key" 2>/dev/null || true)"
  [ -n "$value" ] || return 0
  printf '%s|%s|%s\n' "$schema" "$key" "$value" >> "$BACKUP"
  return 0
}

# ------------------------------------------------------------------ APPLY

apply_gset() {
  local schema key value current
  read -r schema key value <<< "$E_PARAMS"
  if ! gsettings get "$schema" "$key" >/dev/null 2>&1; then
    warn "chiave non disponibile su questo sistema"
    return 0
  fi
  backup_key "$schema" "$key"
  current="$(gsettings get "$schema" "$key" 2>/dev/null || echo "")"
  if [ "$current" = "$value" ]; then
    info "= gia impostato ($value)"
  elif gsettings set "$schema" "$key" "$value" 2>/dev/null; then
    info "+ $value"
  else
    warn "impossibile impostare il valore"
  fi
  return 0
}

apply_unit() {
  local state
  if ! systemctl --user cat "$E_PARAMS" >/dev/null 2>&1; then
    info "- unita non presente, saltata"
    return 0
  fi
  state="$(systemctl --user is-enabled "$E_PARAMS" 2>/dev/null || true)"
  if [ "$state" = "masked" ]; then
    info "= gia mascherata"
    return 0
  fi
  systemctl --user stop "$E_PARAMS" >/dev/null 2>&1 || true
  if systemctl --user mask "$E_PARAMS" >/dev/null 2>&1; then
    grep -qxF "$E_PARAMS" "$STATE_UNITS" 2>/dev/null || printf '%s\n' "$E_PARAMS" >> "$STATE_UNITS"
    info "+ unita mascherata"
  else
    warn "mascheramento non riuscito"
  fi
  return 0
}

apply_env() {
  local pair key
  if [ "$E_ID" = "mangohud" ] && ! have mangohud; then
    info "- MangoHud non installato, saltato"
    return 0
  fi
  mkdir -p "$(dirname "$ENV_FILE")"
  [ -f "$STATE_ENV" ] || : > "$STATE_ENV"
  if [ ! -f "$ENV_FILE" ]; then
    printf "# %s - variabili d'ambiente per i giochi\n" "$APP" > "$ENV_FILE"
  fi
  local IFS=';'
  for pair in $E_PARAMS; do
    key="${pair%%=*}"
    if grep -q "^${key}=" "$ENV_FILE" 2>/dev/null; then
      if grep -qxF "$E_ID|$pair" "$STATE_ENV" 2>/dev/null; then
        info "= gia presente: $pair"
      elif grep -qF "$APP" "$ENV_FILE" 2>/dev/null; then
        printf '%s\n' "$E_ID|$pair" >> "$STATE_ENV"
        info "= gia presente, adottata: $pair"
      else
        info "- gia presente nel tuo file, lasciato invariato: $pair"
      fi
      continue
    fi
    printf '%s\n' "$pair" >> "$ENV_FILE"
    printf '%s\n' "$E_ID|$pair" >> "$STATE_ENV"
    info "+ $pair"
  done
  return 0
}

apply_power() {
  if ! have powerprofilesctl; then
    info "- powerprofilesctl non installato, saltato"
    return 0
  fi
  local current
  current="$(powerprofilesctl get 2>/dev/null || echo "")"
  if [ -z "$current" ]; then
    info "- daemon di alimentazione non attivo, saltato"
    return 0
  fi
  if [ "$current" = "$E_PARAMS" ]; then
    info "= gia sul profilo $E_PARAMS"
    return 0
  fi
  [ -f "$STATE_POWER" ] || printf '%s\n' "$current" > "$STATE_POWER"
  if powerprofilesctl set "$E_PARAMS" 2>/dev/null; then
    info "+ profilo $E_PARAMS (prima: $current)"
  else
    warn "profilo $E_PARAMS non disponibile"
    rm -f "$STATE_POWER"
  fi
  return 0
}

apply_sysctl() {
  local kv="$E_PARAMS" key prev cur just_recorded=0
  key="${kv%%=*}"
  cur="$(sysctl -n "$key" 2>/dev/null || echo "?")"
  if [ -f "$STATE_SYSCTL" ] && grep -q "^$key|" "$STATE_SYSCTL" 2>/dev/null \
     && [ "$cur" = "${kv#*=}" ] && [ -f "$SYSCTL_FILE" ] && grep -qxF "$kv" "$SYSCTL_FILE" 2>/dev/null; then
    info "= gia impostato ($kv)"
    return 0
  fi
  [ -f "$STATE_SYSCTL" ] || : > "$STATE_SYSCTL"
  if ! grep -q "^$key|" "$STATE_SYSCTL" 2>/dev/null; then
    prev="$(sysctl -n "$key" 2>/dev/null || echo "")"
    if [ -n "$prev" ]; then
      printf '%s|%s\n' "$key" "$prev" >> "$STATE_SYSCTL"
      just_recorded=1
    else
      warn "parametro sconosciuto: $key"
      return 0
    fi
  fi
  if [ ! -f "$SYSCTL_FILE" ] || ! grep -qxF "$kv" "$SYSCTL_FILE" 2>/dev/null; then
    if ! printf '%s\n' "$kv" | run_sudo tee -a "$SYSCTL_FILE" >/dev/null; then
      warn "impossibile scrivere $SYSCTL_FILE (serve la password sudo)"
      if [ "$just_recorded" = 1 ]; then
        grep -v "^$key|" "$STATE_SYSCTL" > "$STATE_SYSCTL.tmp" 2>/dev/null || true
        mv -f "$STATE_SYSCTL.tmp" "$STATE_SYSCTL"
      fi
      return 0
    fi
  fi
  if run_sudo sysctl -w "$kv" >/dev/null 2>&1; then
    info "+ $kv (prima: $cur)"
  else
    warn "impossibile applicare $kv (serve la password sudo)"
  fi
  return 0
}

apply_governor() {
  local prev just_recorded=0
  if [ ! -f "$GOV_FILE" ]; then
    info "- cpufreq non disponibile, saltato"
    return 0
  fi
  if ! grep -qw "performance" /sys/devices/system/cpu/cpu0/cpufreq/scaling_available_governors 2>/dev/null; then
    info "- governor 'performance' non disponibile su questa CPU, saltato"
    return 0
  fi
  [ -f "$STATE_SYSCTL" ] || : > "$STATE_SYSCTL"
  if grep -q "^scaling_governor|" "$STATE_SYSCTL" 2>/dev/null && [ "$(cat "$GOV_FILE")" = "performance" ]; then
    info "= gia su performance"
    return 0
  fi
  if ! grep -q "^scaling_governor|" "$STATE_SYSCTL" 2>/dev/null; then
    prev="$(cat "$GOV_FILE")"
    printf 'scaling_governor|%s\n' "$prev" >> "$STATE_SYSCTL"
    just_recorded=1
  fi
  prev="$(cat "$GOV_FILE")"
  if printf 'performance\n' | run_sudo tee "$GOV_FILE" >/dev/null 2>&1; then
    info "+ governor performance (prima: $prev)"
  else
    warn "impossibile cambiare governor (serve la password sudo)"
    if [ "$just_recorded" = 1 ]; then
      grep -v "^scaling_governor|" "$STATE_SYSCTL" > "$STATE_SYSCTL.tmp" 2>/dev/null || true
      mv -f "$STATE_SYSCTL.tmp" "$STATE_SYSCTL"
    fi
  fi
  return 0
}

apply_action() {
  local out
  case "$E_PARAMS" in
    trim)
      if ! have fstrim; then
        info "- fstrim non installato, saltato"
        return 0
      fi
      out="$(run_sudo fstrim -av 2>/dev/null || true)"
      if [ -n "$out" ]; then printf '%s\n' "$out" | sed 's/^/  /'; else warn "TRIM non riuscito"; fi ;;
    journal)
      out="$(run_sudo journalctl --vacuum-time=14d 2>/dev/null | tail -3 || true)"
      if [ -n "$out" ]; then printf '%s\n' "$out" | sed 's/^/  /'; else warn "pulizia journal non riuscita"; fi ;;
    *)
      warn "azione sconosciuta: $E_PARAMS" ;;
  esac
  return 0
}

# ---------------------------------------------- GIOCHI SPECIFICI: per-app

# legge la prima riga Exec= di un file .desktop
desktop_exec_line() {
  grep -m1 '^Exec=' "$1" 2>/dev/null | cut -d= -f2- || true
}

# rimuove dal comando le assegnazioni delle chiavi date (e un eventuale 'env')
strip_keys_from_exec() {
  local line="$1"; shift
  local -a toks=() keep=()
  local tok key k mine assign=1
  read -ra toks <<< "$line"
  for tok in "${toks[@]}"; do
    if [ "$assign" = 1 ]; then
      case "$tok" in
        env) continue ;;
        *=*)
          key="${tok%%=*}"; mine=0
          for k in "$@"; do
            if [ "$k" = "$key" ]; then mine=1; break; fi
          done
          [ "$mine" = 1 ] && continue
          keep+=("$tok"); continue ;;
        *) assign=0 ;;
      esac
    fi
    keep+=("$tok")
  done
  (IFS=' '; printf '%s' "${keep[*]}")
}

# assicura che le chiavi siano nel comando di avvio del launcher
# $1 = nome file .desktop, resto = chiavi K=V
desktop_ensure_vars() {
  local name="$1"; shift
  local over="$HOME/.local/share/applications/$name" src line tmp
  if [ -f "$over" ]; then src="$over"
  elif [ -f "/usr/share/applications/$name" ]; then src="/usr/share/applications/$name"
  else return 0; fi
  line="$(desktop_exec_line "$src")"
  [ -n "$line" ] || return 0

  local k key missing=() present=()
  for k in "$@"; do
    key="${k%%=*}"
    case "$line" in
      *"$key="*) present+=("$k") ;;
      *)         missing+=("$k") ;;
    esac
  done
  if [ "${#missing[@]}" -eq 0 ]; then
    info "= gia presenti su $name: ${present[*]}"
    return 0
  fi
  if [ "$src" != "$over" ]; then
    mkdir -p "$(dirname "$over")"
    cp -p "$src" "$over"
  fi
  tmp="$over.tmp.$$"
  awk -v ne="Exec=env ${missing[*]} $line" \
      '/^Exec=/{if(!done){print ne; done=1}; next} {print}' "$src" > "$tmp"
  mv -f "$tmp" "$over"
  chmod --reference="$src" "$over" 2>/dev/null || true
  info "+ ${missing[*]} → $name"
  return 0
}

# toglie dal launcher le chiavi indicate (quelle protette da un'altra voce
# vengono lasciate invariati)
# $1 = nome file .desktop, resto = chiavi
desktop_remove_vars() {
  local name="$1"; shift
  [ "$#" -gt 0 ] || return 0
  local over="$HOME/.local/share/applications/$name" sys="/usr/share/applications/$name"
  local line new tmp k
  [ -f "$over" ] || return 0
  line="$(desktop_exec_line "$over")"
  [ -n "$line" ] || return 0

  local -a keep=()
  for k in "$@"; do
    if protected_desktop_key "$name" "$k"; then
      info "= $k su $name tenuta (la usa un'altra voce)"
    else
      keep+=("$k")
    fi
  done
  [ "${#keep[@]}" -gt 0 ] || return 0

  new="$(strip_keys_from_exec "$line" "${keep[@]}")"
  if [ "$new" = "$line" ]; then
    info "= nessuna variabile da rimuovere su $name"
    return 0
  fi
  tmp="$over.tmp.$$"
  awk -v ne="Exec=$new" \
      '/^Exec=/{if(!done){print ne; done=1}; next} {print}' "$over" > "$tmp"
  mv -f "$tmp" "$over"

  # se il contenuto coincide con quello di sistema, l'override non serve piu'
  if [ -f "$sys" ] && [ "$(desktop_exec_line "$over")" = "$(desktop_exec_line "$sys")" ]; then
    rm -f "$over"
    info "- $name ripristinato al file di sistema"
  else
    info "- variabili rimosse da $name"
  fi
  return 0
}

# chiavi che non si possono togliere perche' le usa un'altra voce sullo stesso file
protected_desktop_key() {
  local file="$1" key="$2"
  case " $GLOBAL_LAUNCHERS " in
    *" $file "*)
      if [ -f "$STATE_ENV" ] && grep -q "|${key}=" "$STATE_ENV" 2>/dev/null; then
        return 0
      fi ;;
  esac
  if [ -f "$STATE_APPDESK" ] && grep -q "|desktop|${file}|${key}$" "$STATE_APPDESK" 2>/dev/null \
     && ! grep -q "^${E_ID}|desktop|${file}|${key}$" "$STATE_APPDESK" 2>/dev/null; then
    return 0
  fi
  return 1
}

protected_flatpak_key() {
  local ref="$1" key="$2"
  if [ -f "$STATE_FLATPAK" ] && grep -q "|${ref}|${key}$" "$STATE_FLATPAK" 2>/dev/null \
     && ! grep -q "^${E_ID}|${ref}|${key}$" "$STATE_FLATPAK" 2>/dev/null; then
    return 0
  fi
  return 1
}

apply_appenv() {
  local seg rest kind targets vars k t
  local -a segs=() tf=() keys=()
  local any=0

  IFS='+' read -ra segs <<< "$E_PARAMS"
  for seg in "${segs[@]}"; do
    rest="${seg%%@*}"
    vars="${seg#*@}"
    kind="${rest%%:*}"
    targets="${rest#*:}"
    keys=()
    IFS=';' read -ra keys <<< "$vars"

    case "$kind" in
      desktop)
        IFS=',' read -ra tf <<< "$targets"
        for t in "${tf[@]}"; do
          if [ ! -f "$HOME/.local/share/applications/$t" ] && [ ! -f "/usr/share/applications/$t" ]; then
            info "- launcher $t non presente, saltato"
            continue
          fi
          desktop_ensure_vars "$t" "${keys[@]}"
          for k in "${keys[@]}"; do
            grep -qxF "$E_ID|desktop|$t|${k%%=*}" "$STATE_APPDESK" 2>/dev/null \
              || printf '%s|desktop|%s|%s\n' "$E_ID" "$t" "${k%%=*}" >> "$STATE_APPDESK"
          done
          any=1
        done ;;
      flatpak)
        if ! have flatpak; then
          info "- flatpak non installato, saltato"
          continue
        fi
        IFS=',' read -ra tf <<< "$targets"
        for t in "${tf[@]}"; do
          if ! flatpak info "$t" >/dev/null 2>&1; then
            info "- $t non installato, saltato"
            continue
          fi
          for k in "${keys[@]}"; do
            if grep -q "^${k%%=*}=" "$HOME/.local/share/flatpak/overrides/$t" 2>/dev/null; then
              info "= gia presente: $k → flatpak $t"
            elif flatpak override --user --env="$k" "$t" >/dev/null 2>&1; then
              info "+ $k → flatpak $t"
            else
              warn "impossibile impostare $k su $t"
              continue
            fi
            grep -qxF "$E_ID|$t|$k" "$STATE_FLATPAK" 2>/dev/null \
              || printf '%s|%s|%s\n' "$E_ID" "$t" "$k" >> "$STATE_FLATPAK"
            any=1
          done
        done ;;
      *)
        warn "segmento sconosciuto: $kind" ;;
    esac
  done
  if [ "$any" = 0 ]; then
    info "- nessun target trovato per questa voce"
  fi
  return 0
}

# ---------------------------------------------- GAME MODE (solo durante i giochi)

write_game_mode_bin() {
  mkdir -p "$(dirname "$WATCH_BIN")"
  cat > "$WATCH_BIN" << 'WATCHER'
#!/usr/bin/env bash
# bazzite-game-mode — ottimizza la sessione SOLO mentre i giochi girano.
# Installato da bazzite-gnome-optimizer (voce "game-mode").
CONF="${XDG_CONFIG_HOME:-$HOME/.config}/bazzite-gnome-optimizer"
STATE="$CONF/game-mode.state"
BOOST="/etc/bazzite-game-boost-gov"
PAT='[Ss]ober|[Rr]oblox|[Hh]eroic|[Ff]ortnite'
export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=/run/user/$(id -u)/bus}"

save_state() {
  [ -f "$STATE" ] && return 0
  {
    printf 'show-banners|%s\n' "$(gsettings get org.gnome.desktop.notifications show-banners 2>/dev/null)"
    printf 'idle-delay|%s\n' "$(gsettings get org.gnome.desktop.session idle-delay 2>/dev/null)"
    printf 'sleep-ac|%s\n' "$(gsettings get org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type 2>/dev/null)"
  } > "$STATE"
}

game_on() {
  save_state
  gsettings set org.gnome.desktop.notifications show-banners false 2>/dev/null || true
  gsettings set org.gnome.desktop.session idle-delay uint32 0 2>/dev/null || true
  gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type "'nothing'" 2>/dev/null || true
  if [ -x "$BOOST" ]; then sudo -n "$BOOST" on >/dev/null 2>&1 || true; fi
}

game_off() {
  [ -f "$STATE" ] || return 0
  local k v
  while IFS='|' read -r k v; do
    [ -n "$k" ] || continue
    case "$k" in
      show-banners) gsettings set org.gnome.desktop.notifications show-banners "$v" 2>/dev/null || true ;;
      idle-delay)   gsettings set org.gnome.desktop.session idle-delay "$v" 2>/dev/null || true ;;
      sleep-ac)     gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type "$v" 2>/dev/null || true ;;
    esac
  done < "$STATE"
  if [ -x "$BOOST" ]; then sudo -n "$BOOST" off >/dev/null 2>&1 || true; fi
  rm -f "$STATE"
}

trap 'game_off; exit 0' TERM INT

in_game=0
while true; do
  if pgrep -f "$PAT" >/dev/null 2>&1; then
    if [ "$in_game" = 0 ]; then game_on; in_game=1; fi
  else
    if [ "$in_game" = 1 ]; then game_off; in_game=0; fi
  fi
  sleep 2
done
WATCHER
  chmod +x "$WATCH_BIN"
}

revert_game_state() {
  # stessi valori del watcher: usato se il servizio viene fermato durante un gioco
  local k v
  [ -f "$CONF_DIR/game-mode.state" ] || return 0
  while IFS='|' read -r k v; do
    [ -n "$k" ] || continue
    case "$k" in
      show-banners) gsettings set org.gnome.desktop.notifications show-banners "$v" 2>/dev/null || true ;;
      idle-delay)   gsettings set org.gnome.desktop.session idle-delay "$v" 2>/dev/null || true ;;
      sleep-ac)     gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type "$v" 2>/dev/null || true ;;
    esac
  done < "$CONF_DIR/game-mode.state"
  if [ -f "$STATE_BOOST" ] && [ -x "$BOOST_HELPER" ]; then
    run_sudo "$BOOST_HELPER" off >/dev/null 2>&1 || true
  fi
  rm -f "$CONF_DIR/game-mode.state" "$PROCS_FILE"
  info "+ valori di sessione ripristinati"
  return 0
}

apply_watch() {
  if [ -f "$STATE_WATCH" ] && systemctl --user is-enabled bazzite-game-mode.service >/dev/null 2>&1; then
    info "= gia installato e attivo"
    return 0
  fi
  write_game_mode_bin
  mkdir -p "$(dirname "$WATCH_UNIT")"
  cat > "$WATCH_UNIT" << UNIT
[Unit]
Description=Bazzite game mode (ottimizza la sessione mentre giochi)
After=graphical-session.target

[Service]
Type=simple
ExecStart=%h/.local/bin/bazzite-game-mode
Restart=on-failure
RestartSec=3

[Install]
WantedBy=default.target
UNIT
  systemctl --user daemon-reload >/dev/null 2>&1 || true
  if systemctl --user enable --now bazzite-game-mode.service >/dev/null 2>&1; then
    printf 'attivo\n' > "$STATE_WATCH"
    info "+ game mode attivo: notifiche e sospensione disattivate SOLO durante i giochi"
    info "  (i valori tornano indietro appena esce il gioco)"
  else
    warn "impossibile avviare il servizio di game mode"
    rm -f "$WATCH_UNIT" "$WATCH_BIN"
  fi
  return 0
}

# ---------------------------------------------- BOOST CPU DURANTE I GIOCHI

BOOST_HELPER_BODY='#!/usr/bin/env bash
# bazzite-game-boost-gov — helper root (installato da bazzite-gnome-optimizer)
# on  -> salva i governor attuali e passa a performance
# off -> rimette i governor salvati
STATE=/run/bazzite-game-boost-gov.state
case "${1:-}" in
  on)
    [ -f "$STATE" ] && exit 0
    : > "$STATE"
    for f in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
      [ -e "$f" ] || continue
      printf "%s|%s\n" "$f" "$(cat "$f")" >> "$STATE"
      printf "performance\n" > "$f" 2>/dev/null || true
    done
    ;;
  off)
    [ -f "$STATE" ] || exit 0
    while IFS="|" read -r f g; do
      [ -n "$f" ] && printf "%s\n" "$g" > "$f" 2>/dev/null || true
    done < "$STATE"
    rm -f "$STATE"
    ;;
  *) echo "uso: $0 on|off" >&2; exit 2 ;;
esac'

apply_boost() {
  if [ -f "$STATE_BOOST" ]; then
    info "= gia installato"
    return 0
  fi
  if [ ! -f "$GOV_FILE" ]; then
    info "- cpufreq non disponibile, saltato"
    return 0
  fi
  if ! grep -qw "performance" /sys/devices/system/cpu/cpu0/cpufreq/scaling_available_governors 2>/dev/null; then
    info "- governor 'performance' non disponibile su questa CPU, saltato"
    return 0
  fi
  if [ ! -t 0 ] && [ ! -t 1 ] && ! sudo -n true 2>/dev/null; then
    warn "serve la password sudo: rieseguire da un terminale"
    return 0
  fi

  if ! printf '%s\n' "$BOOST_HELPER_BODY" | run_sudo tee "$BOOST_HELPER" >/dev/null; then
    warn "impossibile installare $BOOST_HELPER (serve la password sudo)"
    return 0
  fi
  run_sudo chmod 755 "$BOOST_HELPER" >/dev/null 2>&1 || true

  local u tmp
  u="$(id -un)"
  tmp="$CONF_DIR/sudoers.tmp.$$"
  mkdir -p "$CONF_DIR"
  printf '%s ALL=(root) NOPASSWD: %s on, %s off\n' "$u" "$BOOST_HELPER" "$BOOST_HELPER" > "$tmp"
  if run_sudo install -m 0440 "$tmp" "$BOOST_SUDOERS" >/dev/null 2>&1 \
     && run_sudo visudo -cf "$BOOST_SUDOERS" >/dev/null 2>&1; then
    rm -f "$tmp"
    printf '%s\n' "$u" > "$STATE_BOOST"
    info "+ helper installato: governor performance SOLO durante i giochi"
    info "  (serve anche 'game-mode' per l'accensione automatica)"
  else
    rm -f "$tmp"
    run_sudo rm -f "$BOOST_SUDOERS" "$BOOST_HELPER" 2>/dev/null || true
    warn "installazione dell'helper non riuscita, tutto annullato"
  fi
  return 0
}

apply_item() {
  case "$E_TYPE" in
    gset)     apply_gset ;;
    unit)     apply_unit ;;
    env)      apply_env ;;
    power)    apply_power ;;
    sysctl)   apply_sysctl ;;
    governor) apply_governor ;;
    action)   apply_action ;;
    appenv)   apply_appenv ;;
    watch)    apply_watch ;;
    boost)    apply_boost ;;
    *)        warn "tipo sconosciuto: $E_TYPE" ;;
  esac
}

# ------------------------------------------------------------------ RESTORE

remove_env_pair() {
  local pair="$1" key="${1%%=*}" tmp
  [ -f "$ENV_FILE" ] || return 0
  tmp="$ENV_FILE.tmp"
  grep -v "^${key}=" "$ENV_FILE" > "$tmp" 2>/dev/null || true
  mv -f "$tmp" "$ENV_FILE"
  return 0
}

cleanup_env_file() {
  [ -f "$ENV_FILE" ] || return 0
  if [ -z "$(grep -vE '^[[:space:]]*(#|$)' "$ENV_FILE" 2>/dev/null)" ]; then
    rm -f "$ENV_FILE"
    info "- file variabili rimosso (vuoto)"
  fi
  return 0
}

restore_env_item() {
  local line rid pair removed=0
  [ -f "$STATE_ENV" ] || { info "- nessuna variabile aggiunta"; return 0; }
  local tmp="$STATE_ENV.tmp"
  : > "$tmp"
  while IFS='|' read -r rid pair; do
    if [ -z "$rid" ]; then continue; fi
    if [ "$rid" = "$E_ID" ]; then
      remove_env_pair "$pair"
      removed=$((removed + 1))
    else
      printf '%s|%s\n' "$rid" "$pair" >> "$tmp"
    fi
  done < "$STATE_ENV"
  mv -f "$tmp" "$STATE_ENV"
  if [ "$removed" -gt 0 ]; then
    info "+ variabile/i rimosse: $removed"
  else
    info "- nessuna variabile registrata per questa voce"
  fi
  cleanup_env_file
  return 0
}

restore_env_all() {
  local line pair
  [ -f "$STATE_ENV" ] || { info "- nessuna variabile aggiunta"; return 0; }
  local -a pairs=()
  while IFS='|' read -r _id pair; do
    if [ -n "${pair:-}" ]; then pairs+=("$pair"); fi
  done < "$STATE_ENV"
  if [ "${#pairs[@]}" -eq 0 ]; then
    info "- nessuna variabile aggiunta"
    rm -f "$STATE_ENV"
    return 0
  fi
  local p
  for p in "${pairs[@]}"; do
    remove_env_pair "$p"
    info "+ rimossa $p"
  done
  rm -f "$STATE_ENV"
  cleanup_env_file
  return 0
}

drop_state_line() {
  local key="$1"
  [ -f "$STATE_SYSCTL" ] || return 0
  grep -v "^$key|" "$STATE_SYSCTL" > "$STATE_SYSCTL.tmp" 2>/dev/null || true
  mv -f "$STATE_SYSCTL.tmp" "$STATE_SYSCTL"
  return 0
}

revert_sysctl_key() {
  local key="$1" prev ok=1 cur
  [ -f "$STATE_SYSCTL" ] || return 0
  prev="$(grep "^$key|" "$STATE_SYSCTL" 2>/dev/null | head -1 | cut -d'|' -f2 || true)"
  if [ -z "$prev" ]; then return 0; fi

  # se il valore e' gia quello originale basta dimenticare la voce
  if [ "$key" = "scaling_governor" ]; then
    cur="$(cat "$GOV_FILE" 2>/dev/null || echo "")"
  else
    cur="$(sysctl -n "$key" 2>/dev/null || echo "")"
  fi
  if [ -n "$cur" ] && [ "$cur" = "$prev" ] \
     && { [ "$key" = "scaling_governor" ] || [ ! -f "$SYSCTL_FILE" ] || ! grep -q "^$key=" "$SYSCTL_FILE" 2>/dev/null; }; then
    info "= $key e' gia su $prev"
    drop_state_line "$key"
    return 0
  fi

  if [ "$key" = "scaling_governor" ]; then
    if printf '%s\n' "$prev" | run_sudo tee "$GOV_FILE" >/dev/null 2>&1; then
      info "+ governor riportato a $prev"
    else
      warn "impossibile ripristinare il governor (serve la password sudo)"
      ok=0
    fi
  else
    if [ -f "$SYSCTL_FILE" ]; then
      run_sudo sed -i "/^${key//./\\.}=/d" "$SYSCTL_FILE" 2>/dev/null || ok=0
    fi
    if run_sudo sysctl -w "$key=$prev" >/dev/null 2>&1; then
      info "+ $key riportato a $prev"
    else
      warn "impossibile ripristinare $key (serve la password sudo)"
      ok=0
    fi
    if [ "$ok" = 1 ] && [ -f "$SYSCTL_FILE" ] \
       && [ -z "$(grep -vE '^[[:space:]]*(#|$)' "$SYSCTL_FILE" 2>/dev/null)" ]; then
      run_sudo rm -f "$SYSCTL_FILE" 2>/dev/null || true
    fi
  fi
  if [ "$ok" = 1 ]; then
    drop_state_line "$key"
  fi
  return 0
}

restore_sysctl_all() {
  local line key
  [ -f "$STATE_SYSCTL" ] || { info "- nessuna modifica di sistema"; return 0; }
  local -a keys=()
  while read -r line; do
    if [ -n "$line" ]; then keys+=("${line%%|*}"); fi
  done < "$STATE_SYSCTL"
  local k
  for k in "${keys[@]}"; do
    revert_sysctl_key "$k"
  done
  if grep -q '[^[:space:]]' "$STATE_SYSCTL" 2>/dev/null; then
    warn "alcune voci di sistema non ripristinate: rieseguire 'bazzite-optimizer restore' da terminale"
  else
    rm -f "$STATE_SYSCTL"
  fi
  return 0
}

restore_gset_item() {
  local schema key value found
  read -r schema key value <<< "$E_PARAMS"
  found=""
  if [ -f "$BACKUP" ]; then
    found="$(grep -F "$schema|$key|" "$BACKUP" 2>/dev/null | head -1 | cut -d'|' -f3- || true)"
  fi
  if [ -n "$found" ]; then
    if gsettings set "$schema" "$key" "$found" 2>/dev/null; then
      info "+ valore originale ripristinato: $found"
    else
      warn "impossibile ripristinare $key"
    fi
  else
    if gsettings reset "$schema" "$key" 2>/dev/null; then
      info "+ impostazione riportata al valore di default"
    else
      warn "impossibile ripristinare $key"
    fi
  fi
  return 0
}

restore_unit_item() {
  systemctl --user unmask "$E_PARAMS" >/dev/null 2>&1 || true
  systemctl --user reset-failed "$E_PARAMS" >/dev/null 2>&1 || true
  if [ -f "$STATE_UNITS" ]; then
    grep -vxF "$E_PARAMS" "$STATE_UNITS" > "$STATE_UNITS.tmp" 2>/dev/null || true
    mv -f "$STATE_UNITS.tmp" "$STATE_UNITS"
  fi
  info "+ unita ripristinata"
  return 0
}

restore_power_item() {
  if [ -f "$STATE_POWER" ]; then
    if have powerprofilesctl; then
      powerprofilesctl set "$(cat "$STATE_POWER")" >/dev/null 2>&1 || true
      info "+ profilo riportato a $(cat "$STATE_POWER")"
    fi
    rm -f "$STATE_POWER"
  else
    info "- nessun profilo salvato"
  fi
  return 0
}

restore_appenv_item() {
  local kind file key ref any=0

  if [ -f "$STATE_APPDESK" ]; then
    local tmp="$STATE_APPDESK.tmp"
    : > "$tmp"
    while IFS='|' read -r id kind file key; do
      [ -n "${id:-}" ] || continue
      if [ "$id" != "$E_ID" ]; then
        printf '%s|%s|%s|%s\n' "$id" "$kind" "$file" "$key" >> "$tmp"
        continue
      fi
      any=1
      if [ "$kind" = "desktop" ]; then
        desktop_remove_vars "$file" "$key"
      fi
    done < "$STATE_APPDESK"
    mv -f "$tmp" "$STATE_APPDESK"
    [ -s "$STATE_APPDESK" ] || rm -f "$STATE_APPDESK"
  fi

  if [ -f "$STATE_FLATPAK" ]; then
    local tmp2="$STATE_FLATPAK.tmp"
    : > "$tmp2"
    while IFS='|' read -r id ref key; do
      [ -n "${id:-}" ] || continue
      if [ "$id" != "$E_ID" ]; then
        printf '%s|%s|%s\n' "$id" "$ref" "$key" >> "$tmp2"
        continue
      fi
      any=1
      if protected_flatpak_key "$ref" "$key"; then
        info "= $key su $ref tenuta (la usa un'altra voce)"
        printf '%s|%s|%s\n' "$id" "$ref" "$key" >> "$tmp2"
        continue
      fi
      if have flatpak && flatpak info "$ref" >/dev/null 2>&1; then
        if flatpak override --user --unset-env="${key%%=*}" "$ref" >/dev/null 2>&1; then
          info "- ${key%%=*} rimossa dal flatpak $ref"
        else
          warn "impossibile rimuovere ${key%%=*} da $ref"
        fi
      fi
    done < "$STATE_FLATPAK"
    mv -f "$tmp2" "$STATE_FLATPAK"
    [ -s "$STATE_FLATPAK" ] || rm -f "$STATE_FLATPAK"
  fi

  if [ "$any" = 0 ]; then
    info "- nessuna variabile per-gioco registrata per questa voce"
  fi
  return 0
}

restore_watch_item() {
  if [ ! -f "$STATE_WATCH" ] && [ ! -f "$WATCH_UNIT" ]; then
    info "- game mode non installato"
    return 0
  fi
  # il watcher, ricevendo SIGTERM, rimette da solo i valori di sessione
  systemctl --user disable --now bazzite-game-mode.service >/dev/null 2>&1 || true
  rm -f "$WATCH_UNIT" "$WATCH_BIN"
  systemctl --user daemon-reload >/dev/null 2>&1 || true
  if [ -f "$CONF_DIR/game-mode.state" ]; then
    revert_game_state
  fi
  rm -f "$STATE_WATCH" "$PROCS_FILE"
  info "+ game mode rimosso"
  return 0
}

restore_boost_item() {
  if [ ! -f "$STATE_BOOST" ]; then
    info "- boost CPU non installato"
    return 0
  fi
  if run_sudo "$BOOST_HELPER" off >/dev/null 2>&1; then
    info "+ governor riportati ai valori precedenti"
  fi
  if run_sudo rm -f "$BOOST_SUDOERS" "$BOOST_HELPER" >/dev/null 2>&1; then
    info "+ helper e regola sudoers rimossi"
  else
    warn "impossibile rimuovere $BOOST_HELPER (serve la password sudo)"
  fi
  rm -f "$STATE_BOOST"
  return 0
}

restore_appenv_all() {
  local id kind file key ref saved_id="$E_ID"
  if [ -f "$STATE_APPDESK" ]; then
    while IFS='|' read -r id kind file key; do
      [ -n "${id:-}" ] || continue
      if [ "$kind" = "desktop" ]; then
        E_ID="$id"
        desktop_remove_vars "$file" "$key"
      fi
    done < "$STATE_APPDESK"
    rm -f "$STATE_APPDESK"
  fi
  if [ -f "$STATE_FLATPAK" ]; then
    while IFS='|' read -r id ref key; do
      [ -n "${id:-}" ] || continue
      if have flatpak && flatpak info "$ref" >/dev/null 2>&1; then
        flatpak override --user --unset-env="${key%%=*}" "$ref" >/dev/null 2>&1 \
          && info "- ${key%%=*} rimossa dal flatpak $ref" || true
      fi
    done < "$STATE_FLATPAK"
    rm -f "$STATE_FLATPAK"
  fi
  E_ID="$saved_id"
  return 0
}

restore_item() {
  case "$E_TYPE" in
    gset)     restore_gset_item ;;
    unit)     restore_unit_item ;;
    env)      restore_env_item ;;
    power)    restore_power_item ;;
    sysctl)   revert_sysctl_key "${E_PARAMS%%=*}" ;;
    governor) revert_sysctl_key "scaling_governor" ;;
    action)   info "- operazione una tantum, niente da ripristinare" ;;
    appenv)   restore_appenv_item ;;
    watch)    restore_watch_item ;;
    boost)    restore_boost_item ;;
    *)        warn "tipo sconosciuto: $E_TYPE" ;;
  esac
}

restore_all() {
  step "--- Impostazioni GNOME ---"
  if [ -f "$BACKUP" ]; then
    local n=0 schema key value
    while IFS='|' read -r schema key value; do
      if [ -z "$schema" ]; then continue; fi
      if gsettings set "$schema" "$key" "$value" 2>/dev/null; then
        n=$((n + 1))
      else
        warn "impossibile ripristinare $key"
      fi
    done < "$BACKUP"
    info "$n impostazioni riportate ai valori originali"
  else
    info "- nessun backup presente"
  fi

  step "--- Unità di background ---"
  if [ -f "$STATE_UNITS" ]; then
    local unit
    while read -r unit; do
      if [ -z "$unit" ]; then continue; fi
      systemctl --user unmask "$unit" >/dev/null 2>&1 || true
      systemctl --user reset-failed "$unit" >/dev/null 2>&1 || true
      info "+ $unit ripristinata"
    done < "$STATE_UNITS"
  else
    info "- nessuna unita mascherata"
  fi

  step "--- Profilo di potenza ---"
  if [ -f "$STATE_POWER" ]; then
    if have powerprofilesctl; then
      powerprofilesctl set "$(cat "$STATE_POWER")" >/dev/null 2>&1 || true
      info "+ profilo riportato a $(cat "$STATE_POWER")"
    fi
  else
    info "- nessun profilo salvato"
  fi

  step "--- Variabili d'ambiente ---"
  restore_env_all
  sync_live

  step "--- Sistema ---"
  restore_sysctl_all

  step "--- Giochi specifici ---"
  restore_appenv_all
  if [ -f "$STATE_WATCH" ] || [ -f "$WATCH_UNIT" ]; then
    restore_watch_item
  else
    info "- game mode non installato"
  fi
  if [ -f "$STATE_BOOST" ]; then
    restore_boost_item
  else
    info "- boost CPU non installato"
  fi

  rm -f "$BACKUP" "$STATE_UNITS" "$STATE_POWER" "$STATE_ENV" "$STATE_APPDESK" \
        "$STATE_FLATPAK" "$STATE_WATCH" "$STATE_BOOST" "$PROCS_FILE"
  rm -f "$CONF_DIR"/*.desktop.orig 2>/dev/null || true
  ok "Ripristino completo eseguito."
}

# ------------------------------------------- AMBIENTE APPLICATO "SUBITO"

MARKER_START="# >>> bazzite-gnome-optimizer >>>"
MARKER_END="# <<< bazzite-gnome-optimizer <<<"

want_vars() {
  [ -f "$ENV_FILE" ] || return 0
  grep -vE '^[[:space:]]*(#|$)' "$ENV_FILE" || true
}

block_keys() {
  [ -f "$HOME/.profile" ] || return 0
  awk -v s="$MARKER_START" -v e="$MARKER_END" \
      'index($0,s){k=1;next} index($0,e){k=0;next} k && /=/ {split($0,a,"="); print a[1]}' \
      "$HOME/.profile" || true
}

write_env_block() {
  local file="$1"; shift
  local tmp="$file.tmp.$$" cur=""
  if [ -f "$file" ]; then
    cur="$(awk -v s="$MARKER_START" -v e="$MARKER_END" \
        'index($0,s){k=1;next} index($0,e){k=0;next} k{print}' "$file" 2>/dev/null || true)"
  fi
  if [ "$cur" = "$(printf '%s\n' "$@")" ]; then
    info "= blocco gia presente in ${file/#$HOME/\~}"
    return 0
  fi
  if [ -f "$file" ]; then
    awk -v s="$MARKER_START" -v e="$MARKER_END" \
        'index($0,s){skip=1;next} index($0,e){skip=0;next} !skip' "$file" > "$tmp"
  else
    : > "$tmp"
  fi
  {
    printf '%s\n' "$MARKER_START"
    printf '%s\n' "$@"
    printf '%s\n' "$MARKER_END"
  } >> "$tmp"
  mv -f "$tmp" "$file"
  info "+ variabili scritte in ${file/#$HOME/\~} (valgono per i terminali nuovi)"
}

remove_env_block() {
  local file="$1"
  local tmp="$file.tmp.$$"
  [ -f "$file" ] || return 0
  if ! grep -qF "$MARKER_START" "$file" 2>/dev/null; then return 0; fi
  awk -v s="$MARKER_START" -v e="$MARKER_END" \
      'index($0,s){skip=1;next} index($0,e){skip=0;next} !skip' "$file" > "$tmp"
  mv -f "$tmp" "$file"
  info "- blocco rimosso da ${file/#$HOME/\~}"
}

# chiavi di assegnazione in testa al comando (il nostro prefisso 'env K=V ...')
exec_leading_keys() {
  local line="$1" tok key assign=1
  local -a toks=()
  read -ra toks <<< "$line"
  for tok in "${toks[@]}"; do
    [ "$assign" = 1 ] || break
    case "$tok" in
      env) continue ;;
      *=*) key="${tok%%=*}"; printf '%s\n' "$key" ;;
      *) assign=0 ;;
    esac
  done
  return 0
}

patch_launchers() {
  local -a want=() wantkeys=() drop=()
  local name line k
  for k in "$@"; do want+=("$k"); wantkeys+=("${k%%=*}"); done

  for name in $GLOBAL_LAUNCHERS; do
    local over="$HOME/.local/share/applications/$name"
    drop=()
    if [ -f "$over" ]; then
      line="$(desktop_exec_line "$over")"
      if [ -n "$line" ]; then
        while IFS= read -r k; do
          [ -n "$k" ] || continue
          case " ${wantkeys[*]:-} " in
            *" $k "*) ;;
            *) drop+=("$k") ;;
          esac
        done < <(exec_leading_keys "$line")
      fi
    fi
    # togli prima le chiavi non piu' volute (quelle protette restano)
    if [ "${#drop[@]}" -gt 0 ]; then
      desktop_remove_vars "$name" "${drop[@]}"
    fi
    # poi assicura quelle volute
    if [ "${#want[@]}" -gt 0 ]; then
      desktop_ensure_vars "$name" "${want[@]}"
    fi
  done
  command -v update-desktop-database >/dev/null 2>&1 \
    && update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true

  if [ "${#want[@]}" -gt 0 ]; then
    if pgrep -x steam >/dev/null 2>&1 || pgrep -x Steam >/dev/null 2>&1; then
      info "nota: Steam e' in esecuzione → riavvialo per farle valere"
    fi
    if pgrep -f '[H]eroic' >/dev/null 2>&1; then
      info "nota: Heroic e' in esecuzione → riavvialo per farle valere"
    fi
  fi
  return 0
}

sync_live() {
  local line k
  local -a want=() wantkeys=() oldkeys=()

  while IFS= read -r line; do
    if [ -n "$line" ]; then want+=("$line"); fi
  done < <(want_vars)
  for line in "${want[@]}"; do wantkeys+=("${line%%=*}"); done
  while IFS= read -r line; do
    if [ -n "$line" ]; then oldkeys+=("$line"); fi
  done < <(block_keys)

  step "--- Applicazione subito (senza logout) ---"

  # 1) rimuovi dalla sessione le chiavi non piu' volute
  for k in "${oldkeys[@]}"; do
    case " ${wantkeys[*]:-} " in
      *" $k "*) ;;
      *)
        systemctl --user unset-environment "$k" 2>/dev/null || true
        if have dbus-update-activation-environment; then
          dbus-update-activation-environment --systemd --unset-env="$k" 2>/dev/null || true
        fi
        info "- $k rimossa dalla sessione" ;;
    esac
  done

  # 2) importa quelle volute nel manager systemd e in D-Bus
  if [ "${#want[@]}" -gt 0 ]; then
    set -a
    # shellcheck disable=SC1090
    . "$ENV_FILE"
    set +a
    if systemctl --user import-environment "${wantkeys[@]}" 2>/dev/null; then
      info "+ ${wantkeys[*]} → sessione systemd --user"
    else
      warn "impossibile importare nel manager systemd --user"
    fi
    if have dbus-update-activation-environment; then
      dbus-update-activation-environment --systemd "${wantkeys[@]}" 2>/dev/null \
        && info "+ ${wantkeys[*]} → ambiente di attivazione D-Bus" || true
    fi
  else
    info "- nessuna variabile da applicare"
  fi

  # 3) terminali nuovi (.profile / .bashrc)
  if [ "${#want[@]}" -gt 0 ]; then
    write_env_block "$HOME/.profile" "${want[@]}"
    write_env_block "$HOME/.bashrc" "${want[@]}"
  else
    remove_env_block "$HOME/.profile"
    remove_env_block "$HOME/.bashrc"
  fi

  # 4) launcher dei giochi (Steam, Heroic, Lutris): effetivo al riavvio del launcher
  if [ "${#want[@]}" -gt 0 ]; then
    patch_launchers "${want[@]}"
  else
    patch_launchers
  fi

  return 0
}

# ------------------------------------------------------------------ STATO

print_catalog() {
  local mode="${1:-list}" line id group name danger benefit type params desc mark applied=0
  printf '%-4s %-18s %-14s %-9s %-9s %s\n' "" "ID" "GRUPPO" "PERICOLO" "BENEFICIO" "OTTIMIZZAZIONE"
  for line in "${CATALOG[@]}"; do
    IFS='|' read -r id group name danger benefit type params desc <<< "$line"
    mark=" "
    if [ "$mode" = "status" ] && find_entry "$id" && item_applied; then
      mark="x"
      applied=$((applied + 1))
    fi
    printf '[%s] %-18s %-14s %-9s %-9s %s\n' "$mark" "$id" "$group" "$danger/5" "$benefit/5" "$name"
    printf '     %54s %s\n' "" "$desc"
  done
  APPLIED_COUNT="$applied"
  return 0
}

print_legend() {
  cat << 'EOF'

  PERICOLO   1 innocuo · 2 basso · 3 medio · 4 alto · 5 critico
  BENEFICIO  1 minimo · 2 leggero · 3 buono · 4 alto · 5 massimo
EOF
}

list_cmd() {
  echo "=== Catalogo ottimizzazioni ==="
  print_catalog list
  print_legend
}

status() {
  echo "=== Stato attuale ==="
  print_catalog status
  print_legend
  printf '\n  Applicate: %s su %s\n' "${APPLIED_COUNT:-0}" "${#IDS[@]}"

  echo
  echo "=== Estensioni in conflitto ==="
  if have gnome-extensions; then
    local enabled uuid conflicts=0
    enabled="$(gnome-extensions list --enabled 2>/dev/null || true)"
    for uuid in compiz-alike-magic-lamp-effect@hermes83.github.com hotedge@jonathan.jdoda.ca; do
      if printf '%s\n' "$enabled" | grep -qxF "$uuid"; then
        warn "$uuid"
        info "   attiva: annulla le ottimizzazioni corrispondenti"
        conflicts=1
      fi
    done
    if [ "$conflicts" = 0 ]; then
      info "- nessuna estensione che annulla le ottimizzazioni"
    fi
  else
    info "- gnome-extensions non disponibile"
  fi

  echo
  echo "=== Giochi specifici ==="
  if [ -f "$STATE_APPDESK" ]; then
    info "launcher per-gioco  = $(cut -d'|' -f3 "$STATE_APPDESK" 2>/dev/null | sort -u | tr '\n' ' ')"
  else
    info "launcher per-gioco  = nessuno"
  fi
  if [ -f "$STATE_FLATPAK" ]; then
    info "override flatpak    = $(cut -d'|' -f2 "$STATE_FLATPAK" 2>/dev/null | sort -u | tr '\n' ' ')"
  else
    info "override flatpak    = nessuno"
  fi
  if [ -f "$STATE_WATCH" ]; then
    if systemctl --user is-active --quiet bazzite-game-mode.service 2>/dev/null; then
      info "game mode           = attivo ($(systemctl --user is-enabled bazzite-game-mode.service 2>/dev/null || echo '?'))"
    else
      info "game mode           = installato ma non in esecuzione"
    fi
  else
    info "game mode           = non installato"
  fi
  if [ -f "$STATE_BOOST" ]; then
    info "boost CPU           = installato (attivo solo durante i giochi)"
  else
    info "boost CPU           = non installato"
  fi

  echo
  echo "=== Sistema ==="
  info "vm.swappiness = $(sysctl -n vm.swappiness 2>/dev/null || echo '?')"
  if [ -f "$GOV_FILE" ]; then
    info "governor CPU  = $(cat "$GOV_FILE")"
  fi
  if have fstrim; then
    info "fstrim.timer  = $(systemctl is-enabled fstrim.timer 2>/dev/null || echo '?')"
  fi
  if have powerprofilesctl; then
    info "profilo       = $(powerprofilesctl get 2>/dev/null || echo '?')"
  else
    info "profilo       = powerprofilesctl non installato"
  fi
  if have mangohud; then info "MangoHud      = installato"; else info "MangoHud      = assente"; fi
  if have gamemoderun; then
    info "GameMode      = installato (usare 'gamemoderun mangohud %command%')"
  else
    info "GameMode      = assente"
  fi
  if [ -f "$ENV_FILE" ]; then
    info "variabili     = $(grep -vE '^[[:space:]]*(#|$)' "$ENV_FILE" 2>/dev/null | tr '\n' ' ')"
  else
    info "variabili     = non applicate"
  fi
  return 0
}

# ------------------------------------------------------------------ SELEZIONE

SELECTED=()

select_ids() {
  local mode="$1" out line id group name danger benefit type params desc mark answer n i
  SELECTED=()
  local -a args=()

  if have zenity && { [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; }; then
    for line in "${CATALOG[@]}"; do
      IFS='|' read -r id group name danger benefit type params desc <<< "$line"
      mark="FALSE"
      if [ "$mode" = "restore" ] && find_entry "$id" && item_applied; then mark="TRUE"; fi
      args+=("$mark" "$id" "$group" "$name" "$danger/5" "$benefit/5" "$desc")
    done
    out="$(zenity --list --checklist \
      --title="Bazzite GNOME Optimizer" \
      --text="Seleziona le ottimizzazioni (pericolo e beneficio da 1 a 5):" \
      --width=1000 --height=540 \
      --column="Usa" --column="ID" --column="Gruppo" --column="Nome" \
      --column="Pericolo" --column="Beneficio" --column="Descrizione" \
      --hide-column=2 --print-column=2 --separator=$'\n' \
      "${args[@]}")" || return 1
    while read -r id; do
      if [ -n "$id" ]; then SELECTED+=("$id"); fi
    done <<< "$out"
    return 0
  fi

  if [ -t 0 ]; then
    echo
    printf '%-4s %-18s %-14s %-9s %-9s %s\n' "" "ID" "GRUPPO" "PERICOLO" "BENEFICIO" "NOME"
    i=1
    for line in "${CATALOG[@]}"; do
      IFS='|' read -r id group name danger benefit type params desc <<< "$line"
      mark=" "
      if [ "$mode" = "restore" ] && find_entry "$id" && item_applied; then mark="*"; fi
      printf '%-4s %-18s %-14s %-9s %-9s %s\n' "${mark}$i" "$id" "$group" "$danger/5" "$benefit/5" "$name"
      i=$((i + 1))
    done
    echo
    printf "Numeri separati da virgola (es. 1,3,5), 'tutto' oppure '0' per annullare: "
    answer=""
    read -r answer || answer=""
    case "$answer" in
      ""|0) return 1 ;;
      tutto|all|t) SELECTED=("${IDS[@]}") ;;
      *)
        local IFS=', '
        local -a nums=($answer)
        for n in "${nums[@]}"; do
          if ! [[ "$n" =~ ^[0-9]+$ ]] || [ "$n" -lt 1 ] || [ "$n" -gt "${#IDS[@]}" ]; then
            echo "selezione non valida: $n"
            return 1
          fi
          SELECTED+=("${IDS[$((n - 1))]}")
        done ;;
    esac
    return 0
  fi

  echo "zenity non disponibile e nessun terminale: usare 'bazzite-optimizer apply <id>' da un terminale."
  return 1
}

confirm_danger() {
  local max=0 id msg
  for id in "$@"; do
    if find_entry "$id"; then
      if [ "$E_DANGER" -gt "$max" ]; then max="$E_DANGER"; fi
    fi
  done
  if [ "$max" -lt 4 ]; then return 0; fi
  msg="Attenzione: la selezione contiene ottimizzazioni con pericolo $max/5 (calore, consumo batteria o sicurezza).
Vuoi applicarle comunque?"
  if have zenity && { [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; }; then
    zenity --question --title="Conferma richiesta" --text="$msg" \
      --ok-label="Applica" --cancel-label="Annulla" || return 1
    return 0
  fi
  printf '%s [s/N]: ' "$msg"
  local answer=""
  read -r answer || answer=""
  case "$answer" in
    s|S|si|SI|yes) return 0 ;;
    *) return 1 ;;
  esac
}

# ------------------------------------------------------------------ COMANDI

apply_ids() {
  mkdir -p "$CONF_DIR"
  local id n=0
  for id in "$@"; do
    if find_entry "$id"; then
      printf '\n[%s] %s   (pericolo %s/5 · beneficio %s/5)\n' "$E_ID" "$E_NAME" "$E_DANGER" "$E_BENEFIT"
      apply_item
      n=$((n + 1))
    else
      warn "ottimizzazione sconosciuta: $id"
    fi
  done
  if [ -n "$(want_vars)" ]; then sync_live; fi
  ok "$n voce/i elaborate.
     Ripristino di questa voce:  bazzite-optimizer restore <id>
     Ripristino completo:        bazzite-optimizer restore"
}

cmd_apply() {
  if [ $# -eq 0 ]; then
    if ! select_ids "apply"; then echo "Nessuna selezione."; return 0; fi
    if [ "${#SELECTED[@]}" -eq 0 ]; then echo "Nessuna selezione."; return 0; fi
    confirm_danger "${SELECTED[@]}" || { echo "Annullato."; return 0; }
    apply_ids "${SELECTED[@]}"
    return 0
  fi
  if [ "$1" = "--all" ] || [ "$1" = "--system" ]; then
    if [ "$1" = "--system" ]; then
      echo "(--system non serve piu: swappiness, dirty-ratio, vfs-cache e governor sono voci normali del catalogo)"
    fi
    confirm_danger "${IDS[@]}" || { echo "Annullato."; return 0; }
    apply_ids "${IDS[@]}"
    return 0
  fi
  apply_ids "$@"
}

restore_ids() {
  local id did_env=0
  mkdir -p "$CONF_DIR"
  for id in "$@"; do
    if find_entry "$id"; then
      printf '\n[%s] %s   (pericolo %s/5 · beneficio %s/5)\n' "$E_ID" "$E_NAME" "$E_DANGER" "$E_BENEFIT"
      restore_item
      if [ "$E_TYPE" = "env" ]; then did_env=1; fi
    else
      warn "ottimizzazione sconosciuta: $id"
    fi
  done
  if [ "$did_env" = 1 ]; then sync_live; fi
  ok "Ripristino completato per le voci richieste."
}

cmd_restore_pick() {
  if ! select_ids "restore"; then echo "Nessuna selezione."; return 0; fi
  if [ "${#SELECTED[@]}" -eq 0 ]; then echo "Nessuna selezione."; return 0; fi
  restore_ids "${SELECTED[@]}"
}

usage() {
  cat << EOF
bazzite-gnome-optimizer — ottimizzazioni gaming per Bazzite (GNOME)

Ogni voce ha un rank di pericolo e di beneficio (1-5) e si puo
applicare e ripristinare singolarmente.

Uso: bazzite-optimizer [comando] [id ...]

  list                mostra il catalogo completo con i rank
  status              stato attuale (quali voci sono applicate)
  apply [id ...]      applica: senza id apre il menu di selezione
  apply --all         applica l'intero catalogo
  restore [id ...]    ripristina: senza id ripristina tutto
  env-now             applica subito le variabili d'ambiente (senza logout)
  menu                menu grafico (zenity) o da terminale
  help                questo aiuto

Esempi:
  bazzite-optimizer apply animations fsr
  bazzite-optimizer apply mangohud swappiness
  bazzite-optimizer env-now
  bazzite-optimizer restore mangohud
EOF
}

menu() {
  local choice
  if have zenity && { [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; }; then
    choice="$(zenity --list --radiolist \
      --title="Bazzite GNOME Optimizer" \
      --text="Scegli un'operazione:" \
      --width=620 --height=400 \
      --column=" " --column="ID" --column="Operazione" --column="Descrizione" \
      --hide-column=2 --print-column=2 \
      TRUE  "apply"        "Applica (scegli tu)"      "Menu con pericolo e beneficio di ogni voce" \
      FALSE "apply-all"    "Applica tutto"            "L'intero catalogo, con conferma se c'e pericolo 4+" \
      FALSE "restore-one"  "Ripristina (scegli tu)"   "Solo le voci che sono applicate" \
      FALSE "restore-all"  "Ripristina tutto"         "Torna ai valori originali di tutto" \
      FALSE "env-now"      "Applica subito (senza logout)" "Spinge le variabili in sessione, terminali e launcher" \
      FALSE "list"         "Catalogo e rank"          "Elenco completo senza modificare nulla" \
      FALSE "status"       "Stato attuale"            "Che cosa e applicato adesso")" || exit 0
    case "$choice" in
      apply)       cmd_apply ;;
      apply-all)   cmd_apply --all ;;
      restore-one) cmd_restore_pick ;;
      restore-all) restore_all ;;
      env-now)     sync_live ;;
      list)        list_cmd ;;
      status)      status ;;
      *)           exit 0 ;;
    esac
  elif [ -t 0 ]; then
    local opt
    select opt in \
      "Applica (scegli tu)" \
      "Applica tutto" \
      "Ripristina (scegli tu)" \
      "Ripristina tutto" \
      "Applica subito (senza logout)" \
      "Catalogo e rank" \
      "Stato attuale" \
      "Esci"; do
      case "${REPLY:-}" in
        1) cmd_apply; break ;;
        2) cmd_apply --all; break ;;
        3) cmd_restore_pick; break ;;
        4) restore_all; break ;;
        5) sync_live; break ;;
        6) list_cmd; break ;;
        7) status; break ;;
        8) break ;;
        *) echo "scelta non valida" ;;
      esac
    done
  else
    echo "zenity non disponibile e nessun terminale: usare 'bazzite-optimizer list' da un terminale."
    exit 1
  fi
}

# ------------------------------------------------------------------ DISPATCH

case "${1:-menu}" in
  apply)                 shift; cmd_apply "$@" ;;
  restore|uninstall)     shift; if [ $# -eq 0 ]; then restore_all; else restore_ids "$@"; fi ;;
  restore-ids)           shift; restore_ids "$@" ;;
  env-now|env)           sync_live ;;
  list|lista)            list_cmd ;;
  status|stato)          status ;;
  menu)                  menu ;;
  help|-h|--help)        usage ;;
  *) echo "comando sconosciuto: $1"; usage; exit 1 ;;
esac
