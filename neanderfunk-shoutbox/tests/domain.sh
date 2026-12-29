#!/bin/bash
# domain.sh <ssh-Skript A> <ssh-Skript B>: gemeinsamer Bereich zweier Shoutboxen in einer Domain.
# Beide laufen mit Modul (oder board.py) und haengen im selben Mesh, am besten mit SB_HI=10.
# B wird dabei neu gestartet und kurz vom Mesh getrennt (LINK, Vorgabe enp0s3).
A=$1 B=$2 LINK=${LINK:-enp0s3} ok=0 bad=0
t() { if grep -qE -- "$2" <<< "$3"; then ok=$((ok+1)); echo "ok   $1"; else bad=$((bad+1)); echo "FEHLER $1: erwartet $2, bekam: ${3:0:400}"; fi; }
post() { sh $1 "ubus call shoutbox post '{\"area\":\"domain\",\"name\":\"$2\",\"text\":\"$3\",\"client\":\"$2$RANDOM\"}'" | tr -d '\n\t'; }
texts() { sh $1 'cat /tmp/shoutbox/domain.json' | python3 -c 'import json,sys; print("|".join(m["text"] for m in json.load(sys.stdin)["list"]))'; }
# roh <ssh> <Ziel> <JSON>: ein Paket von Hand, Absender ist die ULA des Geraets
roh() { printf '%s' "$3" | sh $1 "socat -u STDIN UDP6-SENDTO:[$2]:8080"; }
ula() { sh $1 "sed 's/].*//;s/^.//' /tmp/shoutbox/active"; }
S=$RANDOM
t "A sieht B" '"peers": [1-9]' "$(sh $A 'cat /tmp/shoutbox/state.json')"
t "B sieht A" '"peers": [1-9]' "$(sh $B 'cat /tmp/shoutbox/state.json')"
t "A nimmt an" '"ok": *true' "$(post $A Anna "eins $S")"; sleep 1
t "B bekommt es" "eins $S" "$(texts $B)"
t "B antwortet" '"ok": *true' "$(post $B Bert "zwei $S")"; sleep 1
t "Reihenfolge auf A" "eins $S\|zwei $S" "$(texts $A)"
J=$(sh $A 'cat /tmp/shoutbox/domain.json'); t "Herkunft auf A" "\"node\": \"[^\"]+\", \"name\": \"Bert\", \"text\": \"zwei $S\"" "$J"
t "eigene bleibt eigene" "\"text\": \"eins $S\".*\"own\": true" "$J"
sh $B '/etc/init.d/shoutbox restart'; sleep 9
t "B holt nach Neustart alles nach" "eins $S\|zwei $S" "$(texts $B)"
sh $B "ip link set $LINK down"; sleep 1
post $A Anna "drei $S" >/dev/null; post $B Bert "vier $S" >/dev/null; sleep 16
t "getrennt: B ohne drei" "zwei $S\|vier $S\$" "$(texts $B)"
sh $B "ip link set $LINK up"; for i in $(seq 40); do sleep 1; [[ "$(texts $B)" == *"drei $S"* && "$(texts $A)" == *"vier $S"* ]] && break; done; echo "Abgleich nach Wiederverbindung: ${i} s"
t "Abgleich auf A" "drei $S.*vier $S|vier $S.*drei $S" "$(texts $A)"
t "beide Listen gleich" "^$(texts $A | sed 's/[|]/[|]/g')\$" "$(texts $B)"
# Text und Pakete von aussen
Z=$(ula $B); H='"v":1,"run":"test"'
roh $A $Z "{$H,\"t\":\"msg\",\"id\":\"aaaaaaaa$(printf %04x $S)\",\"node\":\"@lokal\",\"name\":\"@Eva:\",\"text\":\"<img src=x> $S\",\"age\":5}"
roh $A $Z "{$H,\"t\":\"msg\",\"id\":\"bbbbbbbb$(printf %04x $S)\",\"node\":\"x\",\"name\":\"Alt\",\"text\":\"zualt $S\",\"age\":99999999999}"
roh $A $Z "{$H,\"t\":\"msg\",\"id\":\"../../etc\",\"node\":\"x\",\"name\":\"Pfad\",\"text\":\"pfad $S\",\"age\":1}"
roh $A $Z "{$H,\"t\":\"msg\",\"id\":\"cccccccc$(printf %04x $S)\",\"node\":\"x\",\"name\":\"Lang\",\"text\":\"lang $S $(printf 'x%.0s' $(seq 200))\",\"age\":1}"
for x in 'kein json' '[]' '{}' '{"v":1}' "{$H,\"t\":\"hi\",\"have\":\"x\",\"node\":7}" "{$H,\"t\":\"hi\",\"have\":[1,null,{}],\"node\":[]}" "{$H,\"t\":\"want\",\"ids\":[null,5]}" "{$H,\"t\":\"ack\",\"id\":{}}" "$(printf '[%.0s' $(seq 1500))"; do roh $A $Z "$x"; done; sleep 1
J=$(sh $B 'cat /tmp/shoutbox/domain.json')
t "fremdes @lokal entschaerft" "\"node\": \"lokal\", \"name\": \"Eva\", \"text\": \"<img src=x> $S\"" "$J"
t "Unbrauchbares abgelehnt" '^0$' "$(grep -cE "zualt $S|pfad $S|lang $S" <<< "$J")"
# Flut: 60 neue Nachrichten in einem Zug, hoechstens 20 je Minute und Router kommen durch
rev() { sh $B 'cat /tmp/shoutbox/domain.json' | python3 -c 'import json,sys; print(json.load(sys.stdin)["rev"])'; }; R0=$(rev)
sh $A "for i in \$(seq 10 69); do printf '{\"v\":1,\"run\":\"test\",\"t\":\"msg\",\"id\":\"dddddd%06x\",\"node\":\"x\",\"name\":\"Flut\",\"text\":\"flut %d\",\"age\":1}' \$((i+$S)) \$i | socat -u STDIN UDP6-SENDTO:[$Z]:8080; done"; sleep 1
N=$(( $(rev) - R0 )); echo "von 60 angenommen: $N"; t "Flut begrenzt" '^(1[0-9]|20)$' "$N"
t "Dienst lebt nach allem" '"ok": *true' "$(post $B Bert "fuenf $S")"
t "kein Absturz im Log" '^0$' "$(sh $B 'logread | grep -ciE "shoutbox.*(exception|Reference error|Type error|Syntax error|Domain-Paket)"')"
echo "$ok ok, $bad Fehler"; [ $bad = 0 ]
