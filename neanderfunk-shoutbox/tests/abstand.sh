#!/bin/bash
# abstand.sh <ssh-Skript> <Board-Log>: Sendeabstand je Kanal und Pause nach der Sendedauer, mit nachgebildetem
# Modul (board.py). Stellt die Kanaele um und danach zurueck. Braucht rund 2 min.
SSH="sh $1" LOG=$2 ok=0 bad=0
t() { if grep -qE -- "$2" <<< "$3"; then ok=$((ok+1)); echo "ok   $1"; else bad=$((bad+1)); echo "FEHLER $1: erwartet $2, bekam: ${3:0:300}"; fi; }
U() { $SSH "ubus call shoutbox post '{\"area\":\"$1\",\"name\":\"Bob\",\"text\":\"$3\",\"client\":\"$2\"}'" | tr -d '\n\t '; }
# Sekunden zwischen zwei Sendungen, nach Text gesucht. $3 $4: erlaubt
zw() {
	local a b; a=$(grep -F "Bob: $1" "$LOG" | grep FUNK | tail -1 | awk '{print $1}'); b=$(grep -F "Bob: $2" "$LOG" | grep FUNK | tail -1 | awk '{print $1}')
	awk -v a="$a" -v b="$b" -v u="$3" -v o="$4" 'BEGIN { d = b - a; print (a != "" && b != "" && d >= u && d <= o ? "gut" : "falsch"), "(" d " s, soll " u " bis " o ")" }'
}
an() { $SSH "uci -q delete shoutbox.main.channel; for c in $(printf "'%s' " "$@"); do uci add_list shoutbox.main.channel=\$c; done; /etc/init.d/shoutbox restart; for i in \$(seq 30); do sleep 1; grep -q 'radio.: .ok' /tmp/shoutbox/state.json 2>/dev/null && break; done; tr -d '\n\t' < /tmp/shoutbox/state.json"; }
Z=$RANDOM; L=$(printf 'x%.0s' $(seq 120))
# Einstellungen koennen auch nur als uci-Delta da sein, deshalb beides sichern
$SSH 'cp /etc/config/shoutbox /tmp/shoutbox.abstand; cp /tmp/.uci/shoutbox /tmp/shoutbox.delta 2>/dev/null; true'

r=$(an '#neanderfunk/ffnef/10' '#nrw/de-nw')
t "Abstand je Kanal in state.json" '"#neanderfunk", "gap": 10.*"#nrw", "gap": 60' "$r"
U mesh1 a1 "$Z-n1" >/dev/null; sleep 1
t "zweite in #nrw wartet lange" '"wait":(5[0-9]|60)' "$(U mesh1 a2 "$Z-n2")"
t "#neanderfunk wartet nur die Sendezeit ab" '"wait":[0-9][,}]' "$(U mesh a3 "$Z-f1")"
t "naechste dort rund 10 s spaeter" '"wait":1[0-9][,}]' "$(U mesh a4 "$Z-f2")"
t "lange danach" '"ok":true' "$(U mesh a5 "$Z-lang$L")"
t "nach der langen mehr Pause" '"wait":[45][0-9]' "$(U mesh a6 "$Z-f3"; U mesh a7 "$Z-f4")"
t "Geraet mit wartender Nachricht" '"queued"' "$(sleep 3; U mesh a7 "$Z-f5")"
sleep 50; for i in $(seq 40); do grep FUNK "$LOG" | grep -qF "Bob: $Z-n2" && break; sleep 1; done
t "#nrw haelt #neanderfunk nicht auf" gut "$(zw "$Z-n1" "$Z-f1" 6 12)"
t "kurz auf kurz" gut "$(zw "$Z-f1" "$Z-f2" 9 13)"
t "kurz auf lang" gut "$(zw "$Z-f2" "$Z-lang" 9 13)"
t "nach lang rund 15 bis 20 s" gut "$(zw "$Z-lang" "$Z-f3" 14 22)"
t "#nrw nach 60 s" gut "$(zw "$Z-n1" "$Z-n2" 59 82)"

r=$(an '#neanderfunk//3' '#nrw/de-nw')
t "unter 10 s geht nicht, ohne Scope" '"#neanderfunk", "gap": 10' "$r"
$SSH "uci -q delete shoutbox.main.channel; uci add_list shoutbox.main.channel=#a/b/c; /etc/init.d/shoutbox restart; sleep 4"
t "unlesbarer Abstand wird gemeldet" 'kein gueltiger Kanal' "$($SSH 'logread | grep shoutbox | tail -5')"
$SSH 'uci -q revert shoutbox; cp /tmp/shoutbox.abstand /etc/config/shoutbox; cp /tmp/shoutbox.delta /tmp/.uci/shoutbox 2>/dev/null; /etc/init.d/shoutbox restart; sleep 5; ls /tmp/shoutbox/active'
echo "$ok ok, $bad Fehler"; [ $bad = 0 ]
