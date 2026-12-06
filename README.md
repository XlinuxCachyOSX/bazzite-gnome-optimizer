# Bazzite GNOME Optimizer

Utility **solo-utente** per **Bazzite (Fedora Atomic) con GNOME** che applica ottimizzazioni per il gaming in modo rapido, tracciabile e **completamente reversibile**.

Ogni ottimizzazione ha un **rank di pericolo** e un **rank di beneficio** (entrambi da 1 a 5) e si può applicare e ripristinare **singolarmente**: scegli solo quelle che ti interessano.

Nessun dipendenza KDE (`zenity` è GTK/GNOME, e senza terminale grafico si usa il menu da terminale).

## Rank

```
PERICOLO    1 innocuo · 2 basso · 3 medio · 4 alto · 5 critico
BENEFICIO   1 minimo · 2 leggero · 3 buono · 4 alto · 5 massimo
```

## Catalogo (24 ottimizzazioni)

| ID | Gruppo | Pericolo | Beneficio | Ottimizzazione |
| :--- | :--- | :---: | :---: | :--- |
| `animations` | Interfaccia | 1/5 | 3/5 | Animazioni GNOME disattivate |
| `hot-corners` | Interfaccia | 1/5 | 2/5 | Angoli caldi disattivati |
| `blank-never` | Interfaccia | 2/5 | 2/5 | Schermo mai in pausa |
| `lock-off` | Interfaccia | 3/5 | 1/5 | Blocco schermo disattivato |
| `throttle-off` | Alimentazione | 2/5 | 2/5 | Nessun throttle a bassa batteria |
| `no-suspend-ac` | Alimentazione | 3/5 | 2/5 | Nessuna sospensione in corrente |
| `power-profile` | Alimentazione | 2/5 | 4/5 | Profilo di potenza *performance* |
| `tracker-fs` | Background | 2/5 | 3/5 | Indicizzazione file (Tracker) |
| `tracker-extract` | Background | 2/5 | 2/5 | Estrazione metadati (Tracker) |
| `tracker-writeback` | Background | 2/5 | 1/5 | Scrittura metadati (Tracker) |
| `fsr` | Giochi | 1/5 | 4/5 | Upscale FSR (Proton/Wine) |
| `mangohud` | Giochi | 2/5 | 3/5 | Overlay MangoHud |
| `sober-hud` | Giochi specifici | 1/5 | 3/5 | MangoHud in Sober (Roblox) |
| `heroic-env` | Giochi specifici | 1/5 | 4/5 | FSR + MangoHud solo per Heroic/Fortnite |
| `game-mode` | Giochi specifici | 2/5 | 4/5 | Game Mode automatico (solo mentre giochi) |
| `game-boost` | Giochi specifici | 4/5 | 4/5 | Governo CPU `performance` solo durante i giochi |
| `no-recent` | Pulizia | 1/5 | 1/5 | Cronologia file recenti disattivata |
| `trash-auto` | Pulizia | 2/5 | 2/5 | Cestino svuotato automaticamente |
| `swappiness` | Sistema | 3/5 | 3/5 | `vm.swappiness=10` |
| `dirty-ratio` | Sistema | 2/5 | 2/5 | `vm.dirty_ratio=10` |
| `vfs-cache` | Sistema | 2/5 | 2/5 | `vm.vfs_cache_pressure=50` |
| `governor` | Sistema | 4/5 | 3/5 | Governo CPU `performance` |
| `trim` | Manutenzione | 1/5 | 2/5 | TRIM immediato sugli SSD |
| `journal` | Manutenzione | 1/5 | 2/5 | Journal di sistema pulito |

Le voci con **pericolo 4/5** richiedono una conferma prima di essere applicate.

## Giochi specifici

Profili **per singola applicazione**, distinti dalle variabili globali: restano attivi anche se togli `fsr`/`mangohud`, e non toccano gli altri giochi.

| ID | Cosa fa |
| :--- | :--- |
| `sober-hud` | `MANGOHUD=1` solo in **Sober/Roblox**: nei due `.desktop` di Sober *e* nell'override flatpak di `org.vinegarhq.Sober` |
| `heroic-env` | FSR + MangoHud solo nel `.desktop` di **Heroic** (quindi solo per i suoi giochi, Fortnite incluso) |
| `game-mode` | Servizio `systemd --user` che, **mentre rileva Sober/Roblox/Heroic/Fortnite**, spegne notifiche e sospensione e le **riattiva da solo** appena il gioco chiude |
| `game-boost` | Stesso meccanismo, ma installa un helper con `sudoers` che porta le CPU a `performance` durante il gioco e **torna indietro all'uscita** |

`game-boost` è l'unica voce del gruppo con pericolo 4/5 (più calore e consumo mentre giochi) e richiede la password `sudo` **da terminale**.

Il `game-mode` salva i valori di sessione in `game-mode.state` e li ripristina anche se il servizio viene fermato a gioco in corso.

## Requisiti

- Bazzite / Fedora Atomic con **GNOME**
- `zenity` *(opzionale)* per il menu grafico con selezione multipla
- Le voci del gruppo **Sistema** e **Manutenzione** chiedono la password `sudo`
- `power-profiles-daemon`, `mangohud`: rilevati automaticamente, se assenti la voce viene saltata

## Installazione

```bash
git clone https://github.com/XlinuxCachyOSX/bazzite-gnome-optimizer.git
cd bazzite-gnome-optimizer
chmod +x install.sh uninstall.sh
./install.sh
```

## Comandi

```bash
bazzite-optimizer list                 # catalogo completo con i rank
bazzite-optimizer status               # che cosa è applicato adesso
bazzite-optimizer apply                # menu di selezione (zenity o terminale)
bazzite-optimizer apply fsr mangohud   # applica solo queste voci
bazzite-optimizer apply --all          # l'intero catalogo (con conferma pericolo 4+)
bazzite-optimizer env-now              # applica SUBITO le variabili (senza logout)
bazzite-optimizer restore              # ripristina TUTTO ai valori originali
bazzite-optimizer restore mangohud     # ripristina solo questa voce
bazzite-optimizer menu                 # menu grafico / da terminale
```

## Applicazione subito, senza logout

`env-now` (eseguito **automaticamente alla fine di ogni `apply`**) spinge le variabili d'ambiente `environment.d` nella sessione corrente in quattro punti:

| Dove | Effetto |
| :--- | :--- |
| `systemctl --user import-environment` | i servizi avviati da `systemd --user` le vedono subito |
| `dbus-update-activation-environment` | le app attivate da D-Bus le vedono subito |
| blocco in `~/.profile` e `~/.bashrc` | i **terminali nuovi** le vedono subito |
| `Exec=env ...` nei `.desktop` di **Steam / Heroic / Lutris** | i giochi le vedono **riavviando il launcher** |

Quindi: niente logout. Basta **riavviare Steam o Heroic** (se erano aperti, il tool te lo dice) e le variabili `WINE_FULLSCREEN_FSR*` e `MANGOHUD` sono attive.

Le app già aperte non possono essere modificate su Wayland: vanno riavviate.

`restore` rimuove tutto in modo simmetrico: unset dalla sessione, blocco rimosso dai file di shell, `.desktop` riportati all'originale (le chiavi per-gioco restano se le rivendica un'altra voce ancora attiva).

Senza interfaccia grafica né terminale (es. da uno script) il menu non si apre: usare `apply <id>`.

## Come funziona la selezione

- **Grafico**: si apre una checklist zenity con colonne *Pericolo* e *Beneficio* per ogni voce.
- **Terminale**: lista numerata, si inseriscono i numeri separati da virgola (`1,3,5`), `tutto` oppure `0` per annullare. Nella selezione di ripristino le voci già applicate sono segnate con `*`.

## Ripristino

Ogni modifica viene salvata prima di essere applicata, in `~/.config/bazzite-gnome-optimizer/`:

- `gsettings.backup` — valori originali delle impostazioni GNOME
- `state.units` — unità systemd mascherate
- `state.power` — profilo di potenza precedente
- `state.env` — variabili d'ambiente aggiunte
- `state.sysctl` — parametri di sistema con il loro valore precedente
- `state.appdesk` / `state.flatpak` — variabili per-gioco (launcher e override flatpak)
- `state.watch` / `state.boost` — game mode e boost CPU installati
- `game-mode.state` — valori di sessione sospesi durante un gioco (ripristino automatico)

```bash
bazzite-optimizer restore          # tutto
bazzite-optimizer restore <id>     # una singola voce
./uninstall.sh                     # ripristina + rimuove il programma
```

Le voci di **Sistema** richiedono `sudo`: se il comando viene eseguito senza terminale (script, launcher) non resta bloccato in attesa della password, fallisce subito con un avviso e tiene da parte il valore originale per il ripristino successivo.

Anche il ripristino delle variabili è **immediato** (unset di sessione, blocchi rimossi, `.desktop` riportati all'originale): non serve il logout.

## Estensioni che annullano le ottimizzazioni

Alcune estensioni GNOME ignorano `enable-animations` o riattivano gli angoli caldi. `bazzite-optimizer status` le segnala:

| Estensione | Effetto | Per disabilitarla |
| :--- | :--- | :--- |
| `compiz-alike-magic-lamp-effect` | forza un'animazione di minimizza/ripristino | `gnome-extensions disable compiz-alike-magic-lamp-effect@hermes83.github.com` |
| `hotedge` | angolo caldo proprio, indipendente da GNOME | `gnome-extensions disable hotedge@jonathan.jdoda.ca` |

Per rimetterle attive: `gnome-extensions enable <uuid>`.
Le app aperte **prima** del cambio conservano il vecchio valore: vanno riavviate (oppure serve il logout, necessario comunque per le variabili d'ambiente).

## Suggerimenti extra (manuali)

Opzioni di avvio consigliate per i giochi in **Steam / Heroic**:

```
gamemoderun mangohud %command%
```

Le variabili scritte in `~/.config/environment.d/90-bazzite-gnome-optimizer.conf` vengono propagate **subito** da `env-now` (sessione, terminali, launcher): non serve il logout, basta riavviare Steam/Heroic.

## Avvertenze

- Le ottimizzazioni sono **reversibili** e non toccano driver, kernel o il layer immutabile di Fedora Atomic.
- Le voci `Sistema` scrivono solo `/etc/sysctl.d/99-bazzite-gnome-optimizer.conf` e vengono rimosso da `restore`.
- `governor` (pericolo 4/5) tiene la CPU al massimo: più calore e, sui laptop, batteria molto più veloce.
- `game-boost` (pericolo 4/5) fa lo stesso **solo durante i giochi**: installa `/etc/bazzite-game-boost-gov` e una riga in `/etc/sudoers.d/`, entrambi rimossi da `restore game-boost`.
- `game-mode` cambia notifiche e sospensione **solo** mentre rileva Sober/Roblox/Heroic/Fortnite, e torna indietro da solo all'uscita del gioco.
- Mascherare Tracker disabilita la ricerca file in background in Nautilus/Files.
- `lock-off` e `no-suspend-ac` riducono la sicurezza o impediscono lo spegnimento automatico del PC: usale se hai presente cosa fanno.

## Licenza

MIT — vedi [LICENSE](LICENSE).
