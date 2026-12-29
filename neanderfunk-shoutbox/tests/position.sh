#!/bin/bash
# Standort des Routers im Modul: uebernehmen, bei zurueckgenommener Freigabe
# wieder loeschen, eine fremde Position in Ruhe lassen.
# Aufruf: position.sh <ssh-Befehl> <Protokoll von board.py>
SSH="sh $1"; LOG=$2; bad=0
t() { if [ "$2" = "$3" ]; then echo "ok     $1"; else echo "FEHLER $1: erwartet '$2', bekommen '$3'"; bad=$((bad + 1)); fi; }
# letzte geschriebene Position nach Zeile $1 des Protokolls, sonst "nichts"
neu() { tail -n +$(($1 + 1)) "$LOG" | sed -n 's/.*position gesetzt //p' | tail -1 | grep . || echo nichts; }
# $1 = uci-Befehle; startet neu und wartet, bis der Dienst wieder aktiv ist
lauf() {
	N=$(wc -l < "$LOG")
	$SSH "L='gluon-node-info.@location[0]'; $1; uci commit gluon-node-info; /etc/init.d/shoutbox restart
		for i in \$(seq 25); do sleep 1; grep -q 'active.: true' /tmp/shoutbox/state.json 2>/dev/null && break; done; sleep 1"
}
A='uci set $L.latitude=51.25001; uci set $L.longitude=7.03002'
$SSH "uci -q get gluon-node-info.@location[0] >/dev/null || uci add gluon-node-info location >/dev/null; rm -f /tmp/shoutbox-position"

lauf "$A; uci set \$L.share_location=1";     t "freigegeben: uebernommen" "51250010 7030020" "$(neu $N)"
t "Merkdatei nur fuer root" 1 "$($SSH "ls -l /tmp/shoutbox-position | grep -c '^-rw------- .* root *root '")"
lauf ":";                                     t "unveraendert: nicht noch einmal geschrieben" nichts "$(neu $N)"
lauf "uci set \$L.share_location=0";          t "Freigabe weg: geloescht" "0 0" "$(neu $N)"
t "Statusseite: keine Position mehr" 1 "$($SSH "grep -c 'loc_set.: false' /tmp/shoutbox/status.json")"
lauf ":";                                     t "danach kein weiteres Schreiben" nichts "$(neu $N)"
lauf "uci set \$L.share_location=1";          t "wieder freigegeben: uebernommen" "51250010 7030020" "$(neu $N)"
lauf "uci -q delete \$L.latitude; uci -q delete \$L.longitude"; t "Koordinaten entfernt: geloescht" "0 0" "$(neu $N)"
lauf "$A";                                    t "wieder eingetragen: uebernommen" "51250010 7030020" "$(neu $N)"
lauf "uci set \$L.latitude=52.5; uci set \$L.share_location=0"; t "geaendert und Freigabe weg: geloescht" "0 0" "$(neu $N)"
lauf "uci set \$L.latitude=52.5; uci set \$L.share_location=1"; t "neuer Standort: uebernommen" "52500000 7030020" "$(neu $N)"
$SSH "rm -f /tmp/shoutbox-position"
lauf "uci set \$L.latitude=48.1; uci set \$L.share_location=0"; t "fremde Position im Modul: bleibt" nichts "$(neu $N)"
lauf "uci set \$L.latitude='abc'; uci set \$L.share_location=0"; t "unbrauchbarer Wert ohne Freigabe: bleibt" nichts "$(neu $N)"
echo "Fehler: $bad"; exit $bad
