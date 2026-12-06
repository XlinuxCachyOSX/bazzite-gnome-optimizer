# Bazzite GNOME Optimizer

Utility **solo-utente** per **Bazzite (Fedora Atomic) con GNOME** che applica un set di ottimizzazioni per il gaming in modo rapido, tracciabile e **completamente reversibile**.

Nessuna modifica ai file di sistema (tranne con `--system`, facoltativo): tutto vive in `~/.config` ed è annullabile con un solo comando.

## Cosa ottimizza

| Area | Modifica | Effetto |
| :--- | :--- | :--- |
| Interfaccia | Animazioni GNOME disattivate | UI più reattiva |
| Interfaccia | Angoli caldi (`hot corners`) disattivati | niente attivazioni accidentali |
| Background | Servizi di indicizzazione **Tracker** mascherati | meno I/O e CPU sprecata |
| Alimentazione | Profilo **performance** (se `power-profiles-daemon` presente) | meno throttle |
| Alimentazione | Nessun passaggio automatico in risparmio a bassa batteria | prestazioni costanti |
| Giochi | `WINE_FULLSCREEN_FSR=1` + `WINE_FULLSCREEN_FSR_STRENGTH=5` | upscale FSR in Proton/Wine |
| Giochi | `MANGOHUD=1` (se MangoHud installato) | overlay prestazioni nei giochi |
| Sistema *(opzionale)* | `vm.swappiness=10` | meno swap, più RAM libera |

## Requisiti

- Bazzite / Fedora Atomic con **GNOME** (immagine GNOME, non KDE)
- `zenity` per il menu grafico *(opzionale: senza, si usa il menu da terminale)*
- `mangohud`, `power-profiles-daemon`: rilevati automaticamente, se assenti vengono saltati

## Installazione

```bash
git clone https://github.com/XlinuxCachyOSX/bazzite-gnome-optimizer.git
cd bazzite-gnome-optimizer
chmod +x install.sh uninstall.sh
./install.sh
```

L'installer copia il comando in `~/.local/bin/bazzite-optimizer`, crea il launcher GNOME e apre il menu.

## Comandi

```bash
bazzite-optimizer status              # stato attuale (non modifica nulla)
bazzite-optimizer apply               # applica le ottimizzazioni utente
bazzite-optimizer apply --system      # idem + vm.swappiness=10 (chiede password)
bazzite-optimizer restore             # ripristina tutto ai valori originali
bazzite-optimizer menu                # menu grafico / da terminale
```

## Come ripristinare

Ogni modifica viene salvata prima di essere applicata, in `~/.config/bazzite-gnome-optimizer/`:

- `gsettings.backup` — valori originali delle impostazioni GNOME
- `state.units` — unità systemd mascherate
- `state.power` — profilo di potenza precedente
- `environment.d.orig` — eventuale file `environment.d` preesistente

```bash
bazzite-optimizer restore        # da terminale
# oppure: ./uninstall.sh         # ripristina + rimuove il programma
```

Dopo `restore`, eseguire il **logout** perché le variabili d'ambiente tornino ai valori originali.

## Suggerimenti extra (manuali)

Opzioni di avvio consigliate per i giochi in **Steam / Heroic**:

```
gamemoderun mangohud %command%
```

Le variabili scritte in `~/.config/environment.d/90-bazzite-gnome-optimizer.conf` hanno effetto al **prossimo login**, non subito.

## Avvertenze

- Le ottimizzazioni sono **reversibili** e non toccano driver, kernel o il layer immutabile di Fedora Atomic.
- `apply --system` scrive solo `/etc/sysctl.d/99-bazzite-gnome-optimizer.conf` e viene rimosso da `restore`.
- Mascherare Tracker disabilita la ricerca file in background in Nautilus/Files.

## Licenza

MIT — vedi [LICENSE](LICENSE).
