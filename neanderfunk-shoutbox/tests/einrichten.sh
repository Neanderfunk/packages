#!/bin/bash
# einrichten.sh <ssh-Skript> <Board-Log> <Steuer-FIFO>: Einrichten eines frisch geflashten Moduls (board.py mit LEER=1).
# Vorher in uci: device des nachgebildeten Moduls, Kanaele. Aendert shoutbox.companion und stellt es zurueck.
SSH="sh $1" LOG=$2 CTL=$3 ok=0 bad=0
t() { if grep -qE -- "$2" <<< "$3"; then ok=$((ok+1)); echo "ok   $1"; else bad=$((bad+1)); echo "FEHLER $1: erwartet $2, bekam: ${3:0:400}"; fi; }
# $1 = uci-Befehle. Ergebnis: was das Modul danach in seinen Flash geschrieben hat, ohne Kanaele und Position
lauf() {
	N=$(wc -l < "$LOG")
	$SSH "C=shoutbox.companion; $1
	uci commit shoutbox; /etc/init.d/shoutbox restart; for i in \$(seq 15); do sleep 1; grep -q '\"radio\": \"ok\"' /tmp/shoutbox/state.json 2>/dev/null && break; done; sleep 1"
	F=$(tail -n +$((N+1)) "$LOG" | grep FLASH | grep -v 'kanal\|position' | sed 's/.*FLASH //' | tr '\n' ';')
}
ID=$($SSH 'tr -d ":\n" < /lib/gluon/core/sysconfig/primary_mac | tail -c 4')
$SSH 'cp /etc/config/shoutbox /tmp/shoutbox.vorher; uci -q delete shoutbox.companion; uci set shoutbox.companion=companion'
lauf :
t "Name" "name DE-FF-$ID;" "$F"; t "Funkwerte" 'funk 869618 62500 8 8 repeat 0;' "$F"; t "Sendeleistung, Heltec V4 begrenzt" 'tx 14;' "$F"; t "Duty Cycle 10 %, RX Delay 0" 'tuning 0 9000;' "$F"
t "Path Hash Mode" 'hashmode 2;' "$F"; t "CAD aus" 'cad off;' "$F"; t "ohne Region: die im Modul bleibt" '^0$' "$(grep -o region <<< "$F" | wc -l)"
t "Name steht auf der Seite" "\"node\": \"DE-FF-$ID\"" "$($SSH 'cat /tmp/shoutbox/state.json')"
lauf 'uci set $C.name_prefix="DE-NW-FFNEF-"; uci set $C.region=de-nw'
t "eigener Namensanfang und Region, sonst nichts" "^name DE-NW-FFNEF-$ID;region de-nw schluessel ok;$" "$F"
lauf :;                                                   t "zweiter Start: nichts geschrieben" '^$' "$F"
echo repeat > "$CTL"; lauf :;                                t "Repeat im Modul an: wird ausgeschaltet" '^funk 869618 62500 8 8 repeat 0;$' "$F"
t "Repeat aus auf der Statusseite" '"repeat": 0' "$($SSH 'cat /tmp/shoutbox/status.json')"
lauf 'uci set $C.name="Testhaus Süd"; uci set $C.tx=12; uci set $C.sf=9'
t "nur Geaendertes" '^name Testhaus Süd;funk 869618 62500 9 8 repeat 0;tx 12;$' "$F"
lauf 'uci set $C.tx=30';                                  t "TX 30: bleibt begrenzt" '^tx 14;$' "$F"
lauf 'uci set $C.name="a:b"; uci set $C.sf=99; uci set $C.region="x y"; uci set $C.dutycycle=0'; t "Unsinn: nichts geschrieben" '^$' "$F"
lauf 'uci set $C.name="x"; uci set $C.provision=0; uci set $C.tx=11'; t "provision=0: nichts geschrieben" '^$' "$F"
$SSH 'cp /tmp/shoutbox.vorher /etc/config/shoutbox; /etc/init.d/shoutbox restart'
echo "$ok ok, $bad Fehler"; [ $bad = 0 ]
