#!/usr/bin/env bash
# Taeglich pg_dump fuer alle miolimOS-Prod-DBs + verschluesselte Off-Site-Kopie,
# dazu die Datenverzeichnisse (Anhaenge!) im selben Lauf und Zeitstempel.
# Cron: 30 4 * * * /home/hans/bin/miolimos-db-backup.sh
#
# - Lokal: /home/hans/miolimos-backups/auto/<db>-YYYYMMDD-HHMMSS.dump
#   Custom-Format (pg_restore-faehig). Retention: 14 taeglich + 8 woechentlich.
# - Off-Site (#545, opt-in via ~/.config/miolimos-backup.conf): jeder Dump +
#   der AES-Signierschluessel werden gpg-symmetrisch (AES256) verschluesselt
#   und per rclone auf ein oder mehrere Remotes (Backblaze B2, Google Drive)
#   geladen. Fehlt die Konfig/rclone/Passphrase, wird der Off-Site-Teil still
#   uebersprungen — der lokale Teil laeuft unveraendert weiter.
# - Dead-Man-Switch (optional): HEALTHCHECK_URL wird am Ende gepingt (bzw.
#   .../fail bei Fehler), damit ein ausbleibendes/fehlerhaftes Backup auffaellt.
set -euo pipefail

# Pfade sind ueberschreibbar, damit der Selbsttest (selftest.sh) das Skript
# gegen ein Wegwerf-Verzeichnis laufen lassen kann. Im Cron-Betrieb greifen
# ausnahmslos die Defaults.
BACKUP_DIR=${BACKUP_DIR:-/home/hans/miolimos-backups/auto}
LOG=${LOG:-/home/hans/log/miolimos-db-backup.log}
CONF=${CONF:-/home/hans/.config/miolimos-backup.conf}
RCLONE=${RCLONE:-/home/hans/bin/rclone}
SIGNING_DIR=${SIGNING_DIR:-/home/hans/miolimos_signing}
mkdir -p "$BACKUP_DIR" "$(dirname "$LOG")"

stamp() { date +"%Y-%m-%d %H:%M:%S"; }
ts=$(date +"%Y%m%d-%H%M%S")
had_error=0

# Welche DBs sichern wir? Mapping name => unix-user (Owner).
#
# #1064 (2026-07-20): Instanzen, die es noch nicht gibt, duerfen hier
# schon stehen — fehlende DBs werden uebersprungen (siehe SKIP unten),
# nicht als Fehler gemeldet. Damit faengt das Backup eine neue Instanz
# automatisch ein, sobald ihre DB angelegt ist, statt darauf zu warten,
# dass jemand an diese Liste denkt. Genau das war die Luecke: die
# immoOS-Instanz lief seit Juli ausserhalb jeder Sicherung.
#
# Wird eine Instanz umbenannt, gehoert BEIDE Seiten hierher: der neue Name
# rein, der alte raus. Der alte Name darf nicht einfach stehenbleiben — er
# wuerde ab dem naechsten Lauf als MISSING gemeldet (siehe Schleife unten).
declare -A DBS=(
  [miolimos_production]=miolimos_src
  [monica_production]=miolimos_monica
  [immoos_production]=hans
  [stocker_production]=hans
)

# Verbindungsweg je DB. Die Kern-Instanzen laufen ueber lokalen TCP mit
# ~/.pgpass (die Cron-Identitaet hans ist NICHT auf miolimos_src/
# miolimos_monica gemapt, peer-Auth scheidet aus). Die Fork-Instanzen
# gehoeren dem Unix-User hans selbst — dort greift peer-Auth ueber den
# Socket, und ein .pgpass-Eintrag existiert gar nicht. Wer hier den
# falschen Weg nimmt, bekommt „no password supplied" statt eines Dumps.
declare -A DB_HOST=(
  [immoos_production]=/var/run/postgresql
  [stocker_production]=/var/run/postgresql
)

# Datenverzeichnisse je Instanz (#1076, Hinweis von immoos_builder).
#
# WARUM DAS HIERHER GEHOERT UND NICHT IN EIN EIGENES SKRIPT: Die Datenbank
# kennt von einem Anhang nur den Pfad, die Datei liegt im Dateisystem. Werden
# beide zu verschiedenen Zeitpunkten gesichert, passt der wiederhergestellte
# Dateibestand nicht zum wiederhergestellten Datenbestand — und der Fehler
# faellt beim Restore nicht auf, weil aus Sicht der DB alles vollstaendig ist.
# Deshalb: derselbe Lauf, derselbe Zeitstempel.
#
# Bis 21.07.2026 war dieser Teil GAR NICHT gesichert. Die DB ging
# verschluesselt nach B2 und Drive, die zugehoerigen Belege nirgendwohin —
# ein Restore haette eine Datenbank voller Verweise auf Dateien ergeben, die
# es nicht mehr gibt.
#
# `miolimos_monica` fehlt hier nicht: die Instanz setzt kein
# MIOLIMOS_DATA_PATH und schreibt darum in den Default ~/miolimos, ist ueber
# den ersten Eintrag also mit abgedeckt.
# Zeilen: "name|pfad|ausschluss,ausschluss" — das dritte Feld ist optional.
# Ueberschreibbar fuer den Selbsttest, im Cron-Betrieb greift die Vorgabe.
#
# Ohne drittes Feld gelten DEFAULT_EXCLUDES. Diese Richtung ist Absicht: Ein
# vergessener Eintrag sichert dann WENIGER als gedacht, nicht mehr — und das
# faellt beim naechsten Blick auf die Archivgroesse auf, waehrend ein
# stillschweigend zu grosses Archiv niemandem auffiele.
#
# `.git` je Verzeichnis verschieden (2026-07-21, nach Gegenrede von
# immoos_builder — ich hatte es global ausgeschlossen):
#
#   miolimos  — ausgeschlossen. Die Historie liegt vollstaendig auf GitHub
#               (Rabisnah/miolimos); ein Restore holt sie mit `git clone` und
#               packt das Archiv darueber. Waeren rund 530 MB taeglich fuer
#               etwas, das schon zweimal woanders liegt.
#   immoos    — ausgeschlossen. 99 der 231 MB sind die Historie eines
#               Demo-Bestands aus synth:docs-Laeufen und einem gut gefuellten
#               Papierkorb; ihr Verlust ist folgenlos.
#   stocker   — MITGESICHERT. Kein Remote, und die Historie ist dort ein
#               benutztes Feature, kein Nebenprodukt: KnowledgeVersionsController
#               (…/history, …/version, …/restore_version) liest sie ueber
#               KiHistory per `git log` aus dem Daten-Repo. Ohne sie waere ein
#               Restore zwar datenvollstaendig, aber die Versionsansicht leer
#               und der Wiederherstellen-Knopf funktionslos — ein Verlust, den
#               man erst bemerkt, wenn jemand wissen will, was vorher in einer
#               Notiz stand. Kostet heute nichts (ein leerer Root-Commit) und
#               waechst mit genau dem Bestand, den man sichern will.
DEFAULT_EXCLUDES=".git,_test-artifacts"

DEFAULT_DATA_DIRS="\
miolimos|/home/hans/miolimos|
immoos|/home/hans/immoos_data|
stocker|/home/hans/stocker_data|_test-artifacts"

declare -A DATA_DIRS=() DATA_EXCLUDES=()
while IFS='|' read -r _name _path _excl; do
  [[ -n "${_name:-}" ]] || continue
  DATA_DIRS[$_name]="$_path"
  DATA_EXCLUDES[$_name]="${_excl:-$DEFAULT_EXCLUDES}"
done <<< "${BACKUP_DATA_DIRS:-$DEFAULT_DATA_DIRS}"

# #2797: ab hier gehoeren die Logzeilen zu diesem Lauf (fuer den Ping-Rumpf).
LAUF_START=$(( $(wc -l < "$LOG" 2>/dev/null || echo 0) + 1 ))
echo "[$(stamp)] backup start" >> "$LOG"

for db in "${!DBS[@]}"; do
  owner="${DBS[$db]}"
  host="${DB_HOST[$db]:-localhost}"
  out="$BACKUP_DIR/${db}-${ts}.dump"
  # Direkt dumpen und ERST im Fehlerfall unterscheiden. Eine vorgeschaltete
  # Existenz-Probe per `psql -l` waere hier falsch: sie verbindet sich auf die
  # Datenbank `postgres`, fuer die es keinen ~/.pgpass-Eintrag gibt (die
  # Eintraege lauten auf die Ziel-DB) — das Ergebnis war „existiert nicht"
  # fuer die wichtigsten DBs, ein stiller Ausfall mit errors=0. Nur ein
  # ausdrueckliches „does not exist" von Postgres zaehlt als „noch nicht
  # angelegt"; jeder andere Fehler bleibt ein Fehler.
  err="$BACKUP_DIR/.dumperr-$$"
  if pg_dump -h "$host" -U "$owner" -d "$db" -Fc -f "$out" 2>"$err"; then
    cat "$err" >>"$LOG"; rm -f "$err"
    size=$(stat -c%s "$out")
    echo "[$(stamp)] ok $db ($size bytes)" >> "$LOG"
  elif grep -qiE 'database "'"$db"'" does not exist' "$err"; then
    cat "$err" >>"$LOG"; rm -f "$err"; rm -f "$out"
    # #1064 Nachtrag 2 (2026-07-21, Hinweis von immoos_builder): „gibt es noch
    # nicht" und „hiess gestern noch anders" sehen beide wie eine fehlende DB
    # aus — mit stillem Skip faellt eine umbenannte oder geloeschte Produktiv-DB
    # lautlos aus der Sicherung, und die Abschlusszeile meldet weiter errors=0.
    # Genau das ist beim Rename miolimmo_production -> stocker_production
    # passiert. Unterscheidungsmerkmal ist der Vorlauf: Liegt fuer diese DB
    # schon ein frueherer Dump im BACKUP_DIR, war sie einmal da — dann ist ihr
    # Verschwinden ein Fehler. Der Bestand der Dumps ist dabei die Zustands-
    # quelle, keine zusaetzliche Statusdatei: er ueberlebt ein geloeschtes
    # State-File und verstummt von selbst, sobald die Retention den letzten
    # alten Dump abgeraeumt hat.
    if compgen -G "$BACKUP_DIR/${db}-*.dump" > /dev/null; then
      last=$(basename "$(ls -1t "$BACKUP_DIR"/${db}-*.dump | head -1)")
      echo "[$(stamp)] MISSING $db (war frueher gesichert, zuletzt $last) — umbenannt oder geloescht?" >> "$LOG"
      had_error=1
    else
      echo "[$(stamp)] skip $db (DB existiert nicht)" >> "$LOG"
    fi
  else
    cat "$err" >>"$LOG"; rm -f "$err"
    echo "[$(stamp)] FAILED $db" >> "$LOG"
    had_error=1
  fi
done

# Retention (lokal):
#  - taeglich: behalte 14 neueste pro DB
#  - woechentlich: zusaetzlich alle Sonntags-Dumps NICHT loeschen (<= 8 Wochen)
for db in "${!DBS[@]}"; do
  i=0
  while IFS= read -r f; do
    i=$((i+1))
    if [[ $i -le 14 ]]; then
      continue
    fi
    age_days=$(( ( $(date +%s) - $(stat -c%Y "$f") ) / 86400 ))
    name=$(basename "$f")
    if [[ $name =~ ${db}-([0-9]{8})- ]]; then
      d="${BASH_REMATCH[1]}"
      dow=$(date -d "${d:0:4}-${d:4:2}-${d:6:2}" +%u)  # 1=Mo..7=So
      if [[ "$dow" == "7" && $age_days -le 56 ]]; then
        continue
      fi
    fi
    rm -f "$f"
    echo "[$(stamp)] retention rm $(basename "$f")" >> "$LOG"
  done < <(ls -1t "$BACKUP_DIR"/${db}-*.dump 2>/dev/null || true)
done

# ── Handabzuege (#2449) ──────────────────────────────────────────────────────
# Vor Eingriffen in immoos/stocker legen die Agenten von Hand einen Abzug
# eine Ebene ueber BACKUP_DIR ab ("…_production-<datum>-vor-<anlass>.dump").
# Geloescht hat die nie jemand: im November 2026 lagen dort 16 GB. Nach
# HANDABZUG_TAGE (Vorgabe 14) sichern sie nichts mehr, was die naechtliche
# Sicherung nicht auch haette — also raeumt dieser Lauf sie weg. Nur die
# beiden Instanzen, nur *.dump, nur diese eine Ebene (nicht BACKUP_DIR).
HANDABZUG_DIR=${HANDABZUG_DIR:-$(dirname "$BACKUP_DIR")}
while IFS= read -r -d '' f; do
  rm -f "$f"
  echo "[$(stamp)] handabzug rm $(basename "$f")" >> "$LOG"
done < <(find "$HANDABZUG_DIR" -maxdepth 1 -type f \
           \( -name 'immoos_production-*.dump' -o -name 'stocker_production-*.dump' \) \
           -mtime +"${HANDABZUG_TAGE:-14}" -print0 2>/dev/null)

# ── Off-Site (#545) ──────────────────────────────────────────────────────────
# Opt-in: nur wenn die Konfig existiert. Source-bar sind:
#   RCLONE_REMOTES="b2:miolimos-backups gdrive:miolimos-backups" (Leerz.-getrennt)
#   BACKUP_PASSPHRASE_FILE=/home/hans/.miolimos-backup-pass        (chmod 600)
#   OFFSITE_RETENTION_DAYS=60        (optional; Datenbank-Abzuege, #1472)
#   OFFSITE_DATA_RETENTION_DAYS=7    (optional; Datenarchive, #1472)
#   OFFSITE_RETENTION_BY_REMOTE="gdrive:x=21" (optional; Dumps je Ziel, #2225)
#   OFFSITE_DATA_RETENTION_BY_REMOTE="gdrive:x=3" (optional; Datenarchive je Ziel, #2447)
#   BACKUP_ALARM_CURL=/pfad/agent.curl (optional; legt nach BACKUP_ALARM_NACH=3
#                                     Fehlnaechten in Folge eine Aufgabe an, #2225)
#   OFFSITE_CAPS="b2:miolimOS=10"    (optional; Grenze je Ziel in GB, #1932 —
#                                     nur fuer Ziele ohne `rclone about`)
#   FUELL_WARNUNG=80 / FUELL_ALARM=90 (optional; Prozent, #1932)
#   HEALTHCHECK_URL=https://hc-ping.com/<uuid>  (optional)
#
# #1472 (Hans, 2026-08-26): „Storage Cap Reached 100%" bei Backblaze.
# Nichts war kaputt — die Menge war rechnerisch zwingend. 481 MB pro Tag mal
# 60 Tage Aufbewahrung sind rund 28 GB, das Dreifache der kostenlosen Grenze.
#
# Deshalb wird nicht mehr pauschal nach OFFSITE_RETENTION_DAYS aufgeraeumt,
# sondern nach Wichtigkeit gestaffelt:
#
#   Datenbank-Abzuege (96 MB/Tag)  — 60 Tage. Klein und das eigentlich
#                                    Kritische; hier zaehlt Tiefe.
#   Datenarchive     (385 MB/Tag)  — 7 Tage. Gross und von Tag zu Tag fast
#                                    unveraendert; 60 Vollkopien desselben
#                                    Verzeichnisses sind keine 60-fache
#                                    Sicherheit, nur 60-facher Platz.
#
# Beharrungszustand danach: rund 8,5 GB statt 28.
#
# #1932 (2026-10-12): Dieselbe Meldung kam wieder — und die Rechnung von oben
# stimmt nicht mehr. Gemessen an diesem Tag: Abzuege 300 MB/Tag (nicht 96),
# weil die Fork-Datenbanken gewachsen sind (stocker 133 MB, immoos 150 MB je
# Tag gegen miolimOS 17 MB). Bei 60 Tagen Tiefe sind das allein 18 GB. Im
# B2-Bucket lagen 9,5 von 10 GiB, davon 5,5 GB stocker-Abzuege.
# Die Tiefe/Kosten-Frage liegt bei Hans; was hier NICHT mehr passieren darf,
# ist das stille Hineinlaufen — dafuer sorgt `fuellstand` weiter unten.
#
# Das Muster trifft die Archive aus der Datenverzeichnis-Schleife oben
# (`${inst}-data-${ts}.tar.gz.gpg`). Der Signierschluessel heisst
# `signing-…tar.gz.gpg` und faellt bewusst NICHT darunter: winzig, und ohne
# ihn ist ein Restore wertlos.
DATEN_MUSTER="*-data-*.tar.gz.gpg"

# Aufraeumen mit Vermerk. Frueher stand hier `|| true` — ein fehlgeschlagenes
# Aufraeumen war damit unsichtbar, und das Einzige, woran man es gemerkt
# haette, ist genau die Mail, die diese Aufgabe ausgeloest hat. Ein Backup,
# das nicht aufraeumt, laeuft in die Grenze und dann irgendwann ins Leere.
# Deshalb zaehlt der Fehlschlag jetzt als Fehler und geht ueber den
# Dead-Man-Switch hinaus in die Welt.
#
# #1932 (Hans, 2026-10-12): Bei Google Drive gab das Aufraeumen KEINEN Platz
# frei. rclone loescht dort standardmaessig in den Papierkorb, und der zaehlt
# gegen das Kontingent — gemessen lagen 2,5 GB abgelaufener Sicherungen darin,
# bei 15 GB Gesamtgroesse. Die Aufbewahrung lief also sauber durch („retention
# ok") und das Konto fuellte sich trotzdem weiter. `--drive-use-trash=false`
# loescht endgueltig; fuer andere Ziele ist die Option wirkungslos.
# #2797: Google Drive brach grosse Datenarchive (stocker-data ~690 MB) an
# 4 von 7 Tagen mit „rateLimitExceeded" ab: Ohne eigene client_id teilt rclone
# sich EIN Google-Projekt mit allen rclone-Nutzern, das Minutenkontingent ist
# gemeinsam. Groessere Stuecke = weniger Anfragen (8 MB Vorgabe → 64 MB:
# ~86 → ~11 Anfragen je Archiv; kostet je Uebertragung 64 MB RAM). Die
# eigentliche Abhilfe ist eine eigene client_id (DISASTER_RECOVERY.md).
DRIVE_CHUNK_SIZE=${DRIVE_CHUNK_SIZE:-64M}
ziel_optionen() { # ziel_optionen <remote> — zusaetzliche rclone-Optionen je Zieltyp
  local name="${1%%:*}"
  if "$RCLONE" listremotes --long 2>/dev/null | grep -qE "^${name}:[[:space:]]+drive\b"; then
    echo "--drive-chunk-size $DRIVE_CHUNK_SIZE"
  fi
}

verfallen() { # verfallen <remote> <was> <tage> <rclone-filter...>
  local remote="$1" was="$2" tage="$3"; shift 3
  if "$RCLONE" delete "$remote/" --min-age "${tage}d" --drive-use-trash=false "$@" 2>>"$LOG"; then
    echo "[$(stamp)] retention ok $remote $was (aelter als ${tage}d)" >>"$LOG"
  else
    echo "[$(stamp)] retention FAILED $remote $was (${tage}d)" >>"$LOG"
    had_error=1
  fi
}

# #1932 (Hans, 2026-10-12): „Storage Cap Reached 100%" — zum zweiten Mal, nach
# #1472. Nichts war kaputt, die Menge ist wieder gewachsen (die Fork-Datenbanken
# liefern heute rund 300 MB Abzuege pro Tag statt der 96 MB von damals). Gelernt:
# Eine Rechnung im Kommentar veraltet, ein Messwert nicht. Deshalb misst der Lauf
# jetzt selbst, wie voll die Ziele sind, und meldet es, BEVOR die Grenze
# zuschlaegt.
#
# Google Drive beantwortet `rclone about`; ein B2-Bucket nicht („doesn't support
# about"). Fuer solche Ziele zaehlt die eigene Belegung gegen eine konfigurierte
# Grenze: OFFSITE_CAPS="b2:miolimOS=10" (GB, Leerzeichen-getrennt). Ohne Grenze
# steht nur die Groesse im Bericht — geraten wird nichts.
FUELL_WARNUNG=${FUELL_WARNUNG:-80}
FUELL_ALARM=${FUELL_ALARM:-90}
FUELL_BERICHT=""

zahl_aus_json() { sed -n "s/.*\"$2\"[[:space:]]*:[[:space:]]*\([0-9]\+\).*/\1/p" <<<"$1" | head -1; }

# wert_je_ziel <liste "ziel=wert ..."> <remote> -> Wert oder leer
wert_je_ziel() {
  local eintrag
  for eintrag in $1; do
    [[ "${eintrag%%=*}" == "$2" ]] && { echo "${eintrag##*=}"; return 0; }
  done
  # Ohne Treffer AUSDRUECKLICH 0: Das Skript laeuft unter `set -e`, und eine
  # Zuweisung aus einer fehlschlagenden Ersetzung bricht den ganzen Lauf ab —
  # ein nicht konfiguriertes Ziel haette die Sicherung gekillt.
  return 0
}

grenze_fuer() { wert_je_ziel "${OFFSITE_CAPS:-}" "$1"; } # -> GB oder leer

fuellstand() { # fuellstand <remote> — haengt eine Zeile an FUELL_BERICHT an
  local remote="$1" auskunft total used grenze groesse bytes prozent=""
  auskunft=$("$RCLONE" about "$remote" --json 2>/dev/null) || auskunft=""
  total=$(zahl_aus_json "$auskunft" total); used=$(zahl_aus_json "$auskunft" used)
  if [[ -n "$total" && -n "$used" && "$total" -gt 0 ]]; then
    prozent=$(( used * 100 / total ))
    FUELL_BERICHT+="$remote: $(( used / 1073741824 )) von $(( total / 1073741824 )) GiB (${prozent}%)"$'\n'
  else
    groesse=$("$RCLONE" size "$remote" --json 2>/dev/null) || groesse=""
    bytes=$(zahl_aus_json "$groesse" bytes)
    grenze=$(grenze_fuer "$remote")
    if [[ -n "$bytes" && -n "$grenze" && "$grenze" -gt 0 ]]; then
      # #2225: Echte GB (10^9), wie der Anbieter rechnet. Mit GiB meldete die
      # Anzeige 86 %, als Backblaze bereits ablehnte.
      prozent=$(( bytes * 100 / (grenze * 1000000000) ))
      FUELL_BERICHT+="$remote: $(( bytes / 1000000000 )) von ${grenze} GB (${prozent}%)"$'\n'
    elif [[ -n "$bytes" ]]; then
      FUELL_BERICHT+="$remote: $(( bytes / 1073741824 )) GiB belegt (keine Grenze konfiguriert)"$'\n'
    else
      FUELL_BERICHT+="$remote: Fuellstand nicht ermittelbar"$'\n'
      return 0
    fi
  fi

  [[ -z "$prozent" ]] && return 0
  if (( prozent >= FUELL_ALARM )); then
    # Ein Alarm geht ueber den Dead-Man-Switch hinaus in die Welt — sonst
    # merkt es wieder nur die Mail des Anbieters, und zwar zu spaet.
    echo "[$(stamp)] FUELLSTAND ALARM $remote ${prozent}% (>= ${FUELL_ALARM}%)" >>"$LOG"; had_error=1
  elif (( prozent >= FUELL_WARNUNG )); then
    echo "[$(stamp)] Fuellstand-Warnung $remote ${prozent}% (>= ${FUELL_WARNUNG}%)" >>"$LOG"
  else
    echo "[$(stamp)] Fuellstand $remote ${prozent}%" >>"$LOG"
  fi
}

# #2658 (02.12.2026): Die LOKALE Platte lief voll (98 %), das immoos-Archiv
# brach mit „No space left on device" ab. Vorher wusste das niemand: gemessen
# wurden nur die Ziele. Jetzt steht die Platte mit im Ping-Rumpf, mit
# denselben Schwellen. Und kein Archiv wird mehr begonnen, wenn es die Platte
# fuellen koennte -- ein voller Datentraeger trifft nicht nur die Sicherung,
# sondern auch die Produktiv-Datenbanken auf derselben Platte.
PLATZ_RESERVE_GB=${PLATZ_RESERVE_GB:-3}
PLATTE_WARNUNG=${PLATTE_WARNUNG:-$FUELL_WARNUNG}
PLATTE_ALARM=${PLATTE_ALARM:-$FUELL_ALARM}

frei_bytes() { df --output=avail -B1 "$1" | tail -1 | tr -d ' '; }

platte_fuellstand() {
  local zeile groesse belegt prozent
  zeile=$(df --output=size,used -B1 "$BACKUP_DIR" | tail -1) || return 0
  read -r groesse belegt <<<"$zeile"
  [[ -n "$groesse" && "$groesse" -gt 0 ]] || return 0
  prozent=$(( belegt * 100 / groesse ))
  FUELL_BERICHT+="Platte lokal: $(( belegt / 1000000000 )) von $(( groesse / 1000000000 )) GB (${prozent}%)"$'\n'
  if (( prozent >= PLATTE_ALARM )); then
    echo "[$(stamp)] FUELLSTAND ALARM Platte lokal ${prozent}% (>= ${PLATTE_ALARM}%)" >>"$LOG"; had_error=1
  elif (( prozent >= PLATTE_WARNUNG )); then
    echo "[$(stamp)] Fuellstand-Warnung Platte lokal ${prozent}% (>= ${PLATTE_WARNUNG}%)" >>"$LOG"
  else
    echo "[$(stamp)] Fuellstand Platte lokal ${prozent}%" >>"$LOG"
  fi
  return 0
}

offsite() {
  [[ -f "$CONF" ]] || { echo "[$(stamp)] offsite: keine Konfig ($CONF) — uebersprungen" >>"$LOG"; return 0; }
  # shellcheck disable=SC1090
  source "$CONF"
  : "${RCLONE_CONFIG:=/home/hans/.config/rclone/rclone.conf}"
  export RCLONE_CONFIG
  # #2295: Ist die Aussenkopie KONFIGURIERT (Konfigdatei da), aber nicht
  # ausfuehrbar, ist das ein Fehler, kein Ueberspringen. Vorher ging in diesen
  # drei Faellen der Erfolgs-Ping raus — wochenlang keine Aussenkopie, die
  # Ueberwachung gruen.
  if [[ ! -x "$RCLONE" ]]; then echo "[$(stamp)] offsite FEHLT: rclone nicht ausfuehrbar ($RCLONE)" >>"$LOG"; had_error=1; return 0; fi
  if [[ -z "${BACKUP_PASSPHRASE_FILE:-}" || ! -f "${BACKUP_PASSPHRASE_FILE:-/nonexistent}" ]]; then
    echo "[$(stamp)] offsite FEHLT: Passphrase-Datei (${BACKUP_PASSPHRASE_FILE:-nicht gesetzt})" >>"$LOG"; had_error=1; return 0
  fi
  if [[ -z "${RCLONE_REMOTES:-}" ]]; then echo "[$(stamp)] offsite FEHLT: RCLONE_REMOTES leer" >>"$LOG"; had_error=1; return 0; fi

  local enc_files=() enc src sigtar
  # 0) Datenverzeichnisse einpacken (#1076). Bewusst NUR off-site: die
  #    Dateien liegen ja schon lokal, eine zweite lokale Kopie schuetzt vor
  #    gar nichts und kostet nur Platz. Das fertige .gpg wird nach dem Upload
  #    wieder entfernt, genau wie beim Signierschluessel.
  local dtar
  for inst in "${!DATA_DIRS[@]}"; do
    dir="${DATA_DIRS[$inst]}"
    if [[ ! -d "$dir" ]]; then
      # Anders als bei den DBs gilt hier: eingetragen = muss existieren. Ein
      # Datenverzeichnis legt der Betreiber beim Einrichten der Instanz an,
      # es entsteht nicht von selbst beim ersten Start. Ein Eintrag ohne
      # Verzeichnis ist deshalb immer ein Fehler und nie ein Vorgriff.
      echo "[$(stamp)] FAILED $inst-data (Verzeichnis $dir fehlt)" >>"$LOG"
      had_error=1
      continue
    fi
    dtar="$BACKUP_DIR/${inst}-data-${ts}.tar.gz"
    local -a ex=() du_ex=(); local _p
    IFS=',' read -ra _parts <<< "${DATA_EXCLUDES[$inst]}"
    for _p in "${_parts[@]}"; do [[ -n "$_p" ]] && { ex+=(--exclude="$_p"); du_ex+=(--exclude="$_p"); }; done
    # #2658: Platz vorher pruefen. Obergrenze fuer das Archiv ist die
    # Rohgroesse (gz + gpg machen es hoechstens unwesentlich groesser), dazu
    # PLATZ_RESERVE_GB, die immer frei bleiben.
    local roh frei
    roh=$(du -sb "${du_ex[@]}" "$dir" 2>/dev/null | cut -f1) || roh=""
    frei=$(frei_bytes "$BACKUP_DIR") || frei=""
    if [[ -n "$roh" && -n "$frei" ]] && (( frei < roh + PLATZ_RESERVE_GB * 1000000000 )); then
      echo "[$(stamp)] FAILED $inst-data (zu wenig Platz: frei $(( frei / 1000000000 )) GB, braucht bis $(( roh / 1000000000 )) GB + ${PLATZ_RESERVE_GB} GB Reserve)" >>"$LOG"
      had_error=1
      continue
    fi
    # #2658: tar direkt in gpg statt erst ein .tar.gz auf die Platte -- vorher
    # lag das Archiv kurzzeitig ZWEIMAL da (und einmal unverschluesselt).
    # pipefail (oben gesetzt) macht einen tar-Fehler zum Fehler der Kette.
    if tar -czf - "${ex[@]}" -C "$(dirname "$dir")" "$(basename "$dir")" 2>>"$LOG" \
       | gpg --batch --yes --symmetric --cipher-algo AES256 \
              --passphrase-file "$BACKUP_PASSPHRASE_FILE" -o "$dtar.gpg" 2>>"$LOG"; then
      echo "[$(stamp)] ok $inst-data ($(stat -c%s "$dtar.gpg") bytes verschluesselt)" >>"$LOG"
      enc_files+=("$dtar.gpg")
    else
      echo "[$(stamp)] FAILED $inst-data (tar/gpg)" >>"$LOG"; had_error=1
      rm -f "$dtar.gpg"   # halbes Archiv nicht liegen lassen
    fi
  done

  # 1) heutige Dumps verschluesseln
  for db in "${!DBS[@]}"; do
    src="$BACKUP_DIR/${db}-${ts}.dump"
    [[ -f "$src" ]] || continue
    enc="$src.gpg"
    if gpg --batch --yes --symmetric --cipher-algo AES256 \
           --passphrase-file "$BACKUP_PASSPHRASE_FILE" -o "$enc" "$src" 2>>"$LOG"; then
      enc_files+=("$enc")
    else
      echo "[$(stamp)] offsite: gpg FAILED $db" >>"$LOG"; had_error=1
    fi
  done
  # 1b) Signierschluessel (#547) mit sichern: tar -> gpg (nur verschluesselt)
  if [[ -d "$SIGNING_DIR" ]]; then
    sigtar="$BACKUP_DIR/signing-${ts}.tar.gz"
    if tar -czf "$sigtar" -C "$(dirname "$SIGNING_DIR")" "$(basename "$SIGNING_DIR")" 2>>"$LOG" \
       && gpg --batch --yes --symmetric --cipher-algo AES256 \
              --passphrase-file "$BACKUP_PASSPHRASE_FILE" -o "$sigtar.gpg" "$sigtar" 2>>"$LOG"; then
      enc_files+=("$sigtar.gpg")
    else
      echo "[$(stamp)] offsite: signing-key gpg/tar FAILED" >>"$LOG"; had_error=1
    fi
    rm -f "$sigtar"
  fi

  # 2) zu jedem Remote hochladen + Remote-Retention
  # #2225: Datenbanken und Schluessel vor den grossen Archiven. Wird der Platz
  # knapp, scheitern so die Archive und nicht die wichtigsten Abzuege -- vorher
  # fehlten stocker und immoos zwei Wochen lang, weil die Archive zuerst kamen.
  local remote f tage_dumps tage_daten geordnet=()
  for f in "${enc_files[@]}"; do
    # shellcheck disable=SC2053
    [[ "$(basename "$f")" == $DATEN_MUSTER ]] || geordnet+=("$f")
  done
  for f in "${enc_files[@]}"; do
    # shellcheck disable=SC2053
    [[ "$(basename "$f")" != $DATEN_MUSTER ]] || geordnet+=("$f")
  done
  for remote in $RCLONE_REMOTES; do
    for f in "${geordnet[@]}"; do
      # shellcheck disable=SC2046
      if "$RCLONE" copy "$f" "$remote/" $(ziel_optionen "$remote") 2>>"$LOG"; then
        echo "[$(stamp)] offsite ok $remote <= $(basename "$f")" >>"$LOG"
      else
        echo "[$(stamp)] offsite FAILED $remote <= $(basename "$f")" >>"$LOG"; had_error=1
      fi
    done
    # #1472: gestaffelt statt pauschal. Reihenfolge egal, die Filter sind
    # zueinander komplementaer — was der eine Aufruf einschliesst, schliesst
    # der andere aus. Kein Objekt faellt durch beide Raster.
    # #2447: auch die Datenarchive je Ziel -- am 22.11.2026 lief Google Drive
    # (15 GB) voll, weil nur die Dumps je Ziel kuerzbar waren.
    tage_daten=$(wert_je_ziel "${OFFSITE_DATA_RETENTION_BY_REMOTE:-}" "$remote")
    verfallen "$remote" "Datenarchive" "${tage_daten:-${OFFSITE_DATA_RETENTION_DAYS:-7}}"  --include "$DATEN_MUSTER"
    # #2225: je Ziel einstellbar -- 60 Tage passen nicht in jedes Kontingent.
    tage_dumps=$(wert_je_ziel "${OFFSITE_RETENTION_BY_REMOTE:-}" "$remote")
    verfallen "$remote" "Dumps"        "${tage_dumps:-${OFFSITE_RETENTION_DAYS:-60}}" --exclude "$DATEN_MUSTER"
    # #1932: NACH dem Aufraeumen messen — vorher waere der Wert zu hoch.
    fuellstand "$remote"
  done

  # 3) lokale .gpg wieder entfernen (unverschluesselte .dump bleiben lokal)
  for f in "${enc_files[@]}"; do rm -f "$f"; done
}
offsite
platte_fuellstand

# ── Aufgabe bei wiederholtem Fehlschlag (#2225) ─────────────────────────────
# Der Waechter meldete drei Wochen lang jede Nacht einen Fehler, und niemand
# griff es auf. Ab BACKUP_ALARM_NACH Fehlnaechten in Folge legt das Skript eine
# Aufgabe an, einmal je Fehlerserie. Ein Erfolg setzt die Serie zurueck.
# Darf die Sicherung selbst nie stoppen: alles mit `|| true` bzw. Status 0.
fehlerserie() {
  local dir="${BACKUP_STATE_DIR:-$HOME/.local/state/miolimos-backup}"
  local tage="$dir/fehlernaechte" gemeldet="$dir/gemeldet" n json
  mkdir -p "$dir" 2>/dev/null || return 0
  if [[ "$had_error" == "0" ]]; then rm -f "$tage" "$gemeldet"; return 0; fi
  grep -qx "$(date +%F)" "$tage" 2>/dev/null || date +%F >>"$tage"
  n=$(wc -l <"$tage")
  (( n >= ${BACKUP_ALARM_NACH:-3} )) || return 0
  [[ ! -e "$gemeldet" && -n "${BACKUP_ALARM_CURL:-}" && -r "${BACKUP_ALARM_CURL:-}" ]] || return 0
  json=$(printf '{"title":"Datensicherung: seit %s Naechten Fehler","description":"Automatisch aus miolimos-db-backup.sh (#2225). Der Lauf endet seit %s Naechten in Folge mit Fehlern. Bitte %s pruefen: Welche Ziele und Datenbanken fehlen, und wie alt ist die letzte Kopie?","assignee_id":%s,"topic_ids":["miolimos-entwicklung"]}' "$n" "$n" "$LOG" "${BACKUP_ALARM_ASSIGNEE:-6}")
  if curl -fsS -m 20 -K "$BACKUP_ALARM_CURL" -X POST -H 'Content-Type: application/json' \
       -d "$json" "${BACKUP_ALARM_API:-https://os.miolim.de/api/v1}/tasks" -o /dev/null 2>>"$LOG"; then
    : >"$gemeldet"
    echo "[$(stamp)] Aufgabe angelegt: seit $n Naechten Fehler" >>"$LOG"
  else
    echo "[$(stamp)] Aufgabe konnte nicht angelegt werden" >>"$LOG"
  fi
  return 0
}
if [[ -f "$CONF" ]]; then
  # shellcheck disable=SC1090
  source "$CONF"
  fehlerserie || true
fi

# ── Dead-Man-Switch ──────────────────────────────────────────────────────────
if [[ -f "$CONF" ]]; then
  # shellcheck disable=SC1090
  source "$CONF"
  if [[ -n "${HEALTHCHECK_URL:-}" ]]; then
    # #1932: Der Fuellstand reist im Ping-Rumpf mit — healthchecks.io zeigt ihn
    # im Verlauf und in der Benachrichtigung. Ein Wert, den man nur im Log
    # findet, hilft genau dann nicht, wenn man ihn braucht.
    ziel="$HEALTHCHECK_URL"
    [[ "$had_error" == "0" ]] || ziel="${HEALTHCHECK_URL%/}/fail"
    # #2797: Bei /fail stehen die Fehlerzeilen DIESES Laufs obenan — die
    # Meldung vom 07.12. zeigte nur den Fuellstand, der Grund stand im Log.
    rumpf="${FUELL_BERICHT:-ohne Fuellstand-Angabe}"
    if [[ "$had_error" != "0" ]]; then
      fehler=$(tail -n +"$LAUF_START" "$LOG" 2>/dev/null \
               | grep -E '^\[[^]]*\] .*(FAILED|MISSING|FEHLT|ALARM)' | head -n 10 || true)
      rumpf="Fehler in diesem Lauf:"$'\n'"${fehler:-(keine Fehlerzeile gefunden, siehe $LOG)}"$'\n\n'"$rumpf"
    fi
    curl -fsS -m 15 --retry 3 --data-raw "$rumpf" \
         "$ziel" -o /dev/null 2>>"$LOG" || true
  fi
fi

echo "[$(stamp)] backup done (errors=$had_error)" >> "$LOG"
