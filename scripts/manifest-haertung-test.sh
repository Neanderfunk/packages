#!/bin/sh
# SPDX-License-Identifier: BSD-3-Clause
#
# Prueft am Knoten, ob autoupdater und nodeplacer-fetch feindliche
# Manifest-Responses schnell abweisen und gueltige weiter annehmen.
# Kriterien und Anlaesse: docs/manifest-haertung-pruefung.md
#
# Aufruf vom Arbeitsplatz aus (nichts wird auf dem Knoten installiert):
#   ssh root@<knoten> sh -s < scripts/manifest-haertung-test.sh
# Optional davor: PORT=8099 LIMIT=60 (Sekunden je Fall)
# GEGENPROBE=1: zusaetzlich feindlich, dann die echten Mirrors. Nur auf
# einem Stand, der neuer ist als der Mirror (frischer Testbuild), sonst
# laedt autoupdater -n das Image herunter.
# TROPF=1: zusaetzlich ein Mirror, der jede Sekunde eine kurze Zeile
# schickt und nie aufhoert. Dauert rund 12 Minuten, weil der Autoupdater
# erst nach 10 und nodeplacer-fetch nach 2 Minuten aufgibt. Eigene Grenzen:
# TROPF_AU=660 TROPF_NP=150 (Sekunden). Nur mit Gluon 2026.1.
#
# Startet ein zweites uhttpd nur auf [::1], legt die Testdateien unter
# /tmp ab und raeumt beides am Ende weg. Flasht nichts, aendert keine uci.
# Exit 0: alle Faelle bestanden, 1: mindestens ein FEHLER.

PORT=${PORT:-8099}
LIMIT=${LIMIT:-60}
TROPF_AU=${TROPF_AU:-660}
TROPF_NP=${TROPF_NP:-150}
M="http://[::1]:$PORT"
D=$(mktemp -d /tmp/mh.XXXXXX) || exit 1
FAIL=0
UP=

aufraeumen() {
	[ -n "$UP" ] && kill "$UP" 2>/dev/null
	# CGI-Reste der endlosen Response
	for p in $(pidof sh); do
		c=$(tr '\0' ' ' < /proc/$p/cmdline 2>/dev/null)
		case "$c" in *"$D"/cgi-bin/*) kill "$p" 2>/dev/null ;; esac
	done
	rm -rf "$D"
}
trap aufraeumen EXIT INT TERM

up() { cut -d' ' -f1 /proc/uptime; }
mem() { awk '/MemAvailable/{print $2}' /proc/meminfo; }

# lauf <ausgabedatei> <befehl...>: mit Zeitgrenze LIMIT, setzt DAUER
lauf() {
	out=$1; shift
	s=$(up)
	"$@" > "$out" 2>&1 &
	pid=$!
	( sleep "$LIMIT"; kill "$pid" 2>/dev/null ) &
	w=$!
	wait "$pid"
	kill "$w" 2>/dev/null
	DAUER=$(awk -v s="$s" '{printf "%.1f", $1-s}' /proc/uptime)
}

# pruefe <name> <ausgabedatei> <muster>: Muster da und unter LIMIT
pruefe() {
	if awk -v d="$DAUER" -v l="$LIMIT" 'BEGIN{exit !(d < l - 1)}' &&
	   grep -qE -- "$3" "$2"; then
		echo "OK      $1 (${DAUER} s)"
	else
		echo "FEHLER  $1 (${DAUER} s), erwartet: $3"
		sed 's/^/        | /' "$2" | head -6
		FAIL=1
	fi
}

hex() { head -c 64 /dev/urandom | hexdump -ve '1/1 "%02x"'; echo; }

BR=$(uci -q get autoupdater.settings.branch)
[ -n "$BR" ] || { echo "kein autoupdater-Branch"; exit 1; }
echo "Knoten $(cat /proc/sys/kernel/hostname), $(cat /lib/gluon/release)"
echo "Branch $BR, Zeitgrenze ${LIMIT} s, RAM frei $(mem) kB"

# Testdaten fuer beide Programme (Dateiname je Programm)
kopf() {
	printf 'BRANCH=%s\nDATE=2026-01-01 00:00:00+01:00\n' "$BR"
	printf 'PRIORITY=0\nFORMAT=1\nEXPIRES=2099-01-01 00:00:00+01:00\n\n'
}
lege() { # lege <fall>: Daten von stdin, je Programm ein Dateiname
	mkdir -p "$D/$1"
	cat > "$D/$1/$BR.manifest"
	cp "$D/$1/$BR.manifest" "$D/$1/nodeplacer.manifest"
}
{ kopf; printf 'x%.0s' $(seq 3000); echo; echo ---; hex; } | lege lang
{ kopf; echo ---; for i in $(seq 100); do hex; done; } | lege sigs
printf '<!DOCTYPE html>\n<html><body>Nicht gefunden</body></html>\n' |
	lege html
{ kopf; echo ---; for i in $(seq 10); do echo "kein hex $i"; done; } |
	lege muell

# endlose Response als CGI, braucht keinen Platz in /tmp
mkdir -p "$D/cgi-bin"
{
	echo '#!/bin/sh'
	echo "printf 'Content-Type: text/plain\r\n\r\n'"
	echo "printf 'BRANCH=$BR\nDATE=2026-01-01 00:00:00+01:00\n'"
	echo "printf 'PRIORITY=0\nFORMAT=1\n\n'"
	echo 'while :; do echo "# fuell 01234567890123456789012345678"; done'
} > "$D/cgi-bin/endlos"
chmod +x "$D/cgi-bin/endlos"

# troepfelnde Response: nie laenger als 1 s Pause, aber ohne Ende
sed 's/^while .*/while sleep 1; do echo "a b c d e"; done/' \
	"$D/cgi-bin/endlos" > "$D/cgi-bin/tropf"
chmod +x "$D/cgi-bin/tropf"

# -t: uhttpd bricht ein CGI sonst nach 60 s selbst ab
uhttpd -f -p "[::1]:$PORT" -h "$D" -x /cgi-bin -t 900 &
UP=$!
sleep 2

# echte Mirrors des Branches fuer die Gegenprobe
ECHT=$(uci -q get autoupdater."$BR".mirror)
O=$D/out

echo "-- autoupdater"
for f in lang sigs; do
	lauf "$O" autoupdater -n "$M/$f"
	pruefe "$f" "$O" 'Response rejected by the receiver'
done
lauf "$O" autoupdater -n "$M/cgi-bin/endlos"
pruefe "endlos" "$O" 'Response rejected by the receiver'
lauf "$O" autoupdater -n "$M/html"
pruefe "html" "$O" 'is not a manifest'
lauf "$O" autoupdater -n "$M/muell"
pruefe "muell" "$O" '10 unparsable line\(s\)'
if [ "$GEGENPROBE" = 1 ] && [ -n "$ECHT" ]; then
	# erst feindlich, dann die echten Mirrors: muss durchkommen
	lauf "$O" autoupdater -n "$M/cgi-bin/endlos" $ECHT
	pruefe "endlos, dann echt" "$O" 'No new firmware available'
fi

# erst der troepfelnde Mirror, dann muell: Die Frist muss greifen und der
# naechste Mirror drankommen
tropf() { # tropf <grenze> <befehl...>
	alt=$LIMIT; LIMIT=$1; shift
	lauf "$O" "$@" "$M/cgi-bin/tropf" "$M/muell"
	pruefe "tropf, Frist" "$O" 'Download took too long'
	pruefe "tropf, naechster Mirror" "$O" '10 unparsable line\(s\)'
	LIMIT=$alt
}
[ "$TROPF" = 1 ] && tropf "$TROPF_AU" autoupdater -n

if [ -x /usr/sbin/nodeplacer-fetch ]; then
	echo "-- nodeplacer-fetch"
	for f in lang sigs html; do
		lauf "$O" nodeplacer-fetch -v "$M/$f"
		pruefe "$f" "$O" 'not a manifest'
	done
	lauf "$O" nodeplacer-fetch -v "$M/cgi-bin/endlos"
	pruefe "endlos" "$O" 'not a manifest'
	lauf "$O" nodeplacer-fetch -v "$M/muell"
	pruefe "muell" "$O" '10 unparsable line\(s\)'
	[ "$TROPF" = 1 ] && tropf "$TROPF_NP" nodeplacer-fetch -v
fi

echo "RAM frei danach $(mem) kB"
[ "$FAIL" = 0 ] && echo "ERGEBNIS: bestanden" || echo "ERGEBNIS: FEHLER"
exit "$FAIL"
