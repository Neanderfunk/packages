#!/bin/bash
# ohne_modul.sh <ssh A> <ssh B>: need_module=0. A verliert dabei die Einstellung nicht dauerhaft, sie steht nur als uci-Delta. Beide mit SB_HI=10.
A=$1 B=$2 ok=0 bad=0 S=$RANDOM
t() { if grep -qE -- "$2" <<< "$3"; then ok=$((ok+1)); echo "ok   $1"; else bad=$((bad+1)); echo "FEHLER $1: erwartet $2, bekam: ${3:0:400}"; fi; }
post() { sh $1 "ubus call shoutbox post '{\"area\":\"$2\",\"name\":\"Anna\",\"text\":\"$3\",\"client\":\"$RANDOM\"}'" | tr -d '\n\t'; }
st() { sh $A 'cat /tmp/shoutbox/state.json 2>/dev/null'; }
sh $A 'uci set shoutbox.main.need_module=1; uci set shoutbox.main.device=/dev/gibtesnicht; /etc/init.d/shoutbox restart; sleep 3'
t "mit Modul-Pflicht: ohne Modul keine Seite" '^$' "$(sh $A 'ls /tmp/shoutbox/active 2>/dev/null; netstat -lnt | grep 8080')"
sh $A 'uci set shoutbox.main.need_module=0; /etc/init.d/shoutbox restart; sleep 4'
t "ohne Pflicht: Seite an" '"active": true' "$(st)"
t "Menueeintrag bleibt beim zweiten start" '^\[fd' "$(sh $A '/etc/init.d/shoutbox start; sleep 3; cat /tmp/shoutbox/active')"
t "keine MeshCore-Kanaele" '"channels": \[ \]' "$(st)"
t "lokal schreiben" '"ok": *true' "$(post $A local "hier $S")"
t "MeshCore-Kanal abgelehnt" '"e": *"(bad|radio)"' "$(post $A mesh "funk $S")"
for i in $(seq 25); do grep -q '"peers": 1' <<< "$(st)" && break; sleep 1; done
t "Domainfunk schreiben" '"ok": *true' "$(post $A domain "weit $S")"; sleep 1
t "kommt bei B an" "weit $S" "$(sh $B 'cat /tmp/shoutbox/domain.json')"
sh $A 'uci -q delete shoutbox.main.device; sleep 1; /etc/init.d/shoutbox restart; for i in $(seq 15); do sleep 1; grep -q "neanderfunk" /tmp/shoutbox/state.json && break; done'
t "Modul da: Kanaele erscheinen" '"name": "#neanderfunk"' "$(st)"
sh $A 'uci revert shoutbox; /etc/init.d/shoutbox restart'
echo "$ok ok, $bad Fehler"; [ $bad = 0 ]
