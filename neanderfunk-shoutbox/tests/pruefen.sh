#!/bin/bash
# pruefen.sh <ssh-Skript> <FIFO des nachgebildeten Boards> <Board-Log>
# Fragt Annahme, Grenzen und Funkempfang ab. Braucht rund 100 s, die Statistik erneuert sich nur jede Minute.
SSH=$1; FIFO=$2; LOG=$3; ok=0; bad=0
A=$($SSH cat /tmp/shoutbox/active); PORT=18080
$SSH -N -D 127.0.0.1:$PORT & T=$!; trap 'kill $T' EXIT; sleep 1
C() { curl -s -g -m 15 -x socks5h://127.0.0.1:$PORT "$@"; }
P() { C -H "Origin: http://$A" -H 'Content-Type: application/json' -d "$1" "http://$A/cgi-bin/post"; }
U() { $SSH "ubus call shoutbox post '$1'" | tr -d '\n\t '; }
t() { if grep -qE -- "$2" <<<"$3"; then ok=$((ok+1)); echo "ok    $1"; else bad=$((bad+1)); echo "FEHLER $1: erwartet $2, bekam: $3"; fi; }
J() { C "http://$A/data/$1.json"; }

for i in $(seq 15); do C "http://$A/" | grep -q "<title>" && break; sleep 1; done; echo "Seite bereit nach Versuch $i"
t "Seite" "<title>Shoutbox" "$(C http://$A/)"
t "Hilfe" "<title>Shoutbox: Hilfe" "$(C http://$A/hilfe.html)"
t "lokal schreiben" '"ok": true' "$(P '{"area":"local","name":"Anna","text":"Hallo <b>Welt</b> äöü 🙂"}')"
t "steht in der Liste" 'Hallo <b>Welt</b> äöü 🙂' "$(J local)"
t "Abstand" '"e": "wait"' "$(P '{"area":"local","name":"Anna","text":"zu schnell"}')"
t "fremde Herkunft" '"bad"' "$(C -H 'Origin: http://boese.example' -d '{"area":"local","name":"Anna","text":"x"}' http://$A/cgi-bin/post)"
t "ohne Herkunft" '"bad"' "$(C -d '{"area":"local","name":"Anna","text":"x"}' http://$A/cgi-bin/post)"
t "fremder Host" '"bad"' "$(C -H 'Host: boese.example' -H 'Origin: http://boese.example' -d '{}' http://$A/cgi-bin/post)"
t "GET auf post" '"bad"' "$(C http://$A/cgi-bin/post)"
t "kaputtes JSON" '"bad"' "$(P '{"area":')"
t "zu grosser Rumpf" '"long"' "$(P "{\"text\":\"$(head -c 6000 /dev/zero | tr '\0' x)\"}")"
t "keine Verzeichnisliste" '40[34]' "$(C -o /dev/null -w '%{http_code}' http://$A/data/)"
t "kein Ausbruch" '40[034]' "$(C -o /dev/null -w '%{http_code}' --path-as-is http://$A/data/../../../../etc/passwd)"
E=$(C -D - -o /dev/null http://$A/data/local.json | tr -d '\r' | sed -n 's/^ETag: //Ip')
t "unveraendert 304" '304' "$(C -o /dev/null -w '%{http_code}' -H "If-None-Match: $E" http://$A/data/local.json)"

t "Name zu kurz" '"name"' "$(U '{"area":"local","name":"A","text":"x","client":"c1"}')"
t "Name nur Leerzeichen" '"name"' "$(U '{"area":"local","name":"   ","text":"x","client":"c1"}')"
t "Text leer" '"empty"' "$(U '{"area":"local","name":"Bob","text":" ","client":"c1"}')"
t "Text zu lang" '"long"' "$(U "{\"area\":\"local\",\"name\":\"Bob\",\"text\":\"$(printf 'x%.0s' {1..161})\",\"client\":\"c1\"}")"
t "falscher Bereich" '"bad"' "$(U '{"area":"x","name":"Bob","text":"x","client":"c1"}')"

t "Funk senden" '"ok":true' "$(U '{"area":"mesh","name":"Bob","text":"Erste per Funk","client":"c2"}')"
sleep 2
t "Board hat gesendet" 'FUNK 1 [0-9]+ Bob: Erste per Funk' "$(cat $LOG)"
t "zweite wartet" '"wait":5[0-9]' "$(U '{"area":"mesh","name":"Cem","text":"Zweite","client":"c3"}')"
t "je Client nur eine" '"queued"|"wait"' "$(sleep 3.2; U '{"area":"mesh","name":"Cem","text":"Dritte","client":"c3"}')"
for i in 4 5 6 7; do U "{\"area\":\"mesh\",\"name\":\"Cem\",\"text\":\"n$i\",\"client\":\"d$i\"}" >/dev/null; done
t "Warteschlange voll" '"full"' "$(U '{"area":"mesh","name":"Cem","text":"n8","client":"d8"}')"
t "Funk zu lang" '"long"' "$(U "{\"area\":\"mesh\",\"name\":\"Bob\",\"text\":\"$(printf 'ä%.0s' {1..75})\",\"client\":\"d9\"}")"

echo 'rx Heltec-Nord: Moin zusammen' > $FIFO
echo 'rx Quartierbox: Erika: Treffen im Hof?' > $FIFO
echo "rxhex $(printf 'Boese\xff\xfe: \x01\x1b[31mrot \xe2\x80\xaeverdreht\xc3' | xxd -p | tr -d '\n')" > $FIFO
echo 'fremd Public-Knoten: gehoert nicht hierher' > $FIFO
echo 'fremd5 Fremder: geheim drei' > $FIFO; echo 'dm geheim eins' > $FIFO; echo 'dm geheim zwei' > $FIFO
echo "rx Lang: $(printf 'y%.0s' {1..150})" > $FIFO
sleep 2; M=$(J mesh)
t "Empfang" '"node": "Heltec-Nord", "name": "", "text": "Moin zusammen"' "$M"
t "Handle getrennt" '"node": "Quartierbox", "name": "Erika", "text": "Treffen im Hof\?"' "$M"
t "bereinigt" '"text": "\[31mrot verdreht"' "$M"
t "gueltiges JSON" 'gut' "$(python3 -c 'import json,sys; json.loads(sys.stdin.buffer.read().decode("utf-8")); print("gut")' <<<"$M" 2>&1 | tail -1)"
echo 'rx2 Rheinland: Gruss aus NRW' > $FIFO; sleep 1
t "zweiter Kanal" 'Gruss aus NRW' "$(J mesh1)"
t "zweiter Kanal nicht im ersten" '^0$' "$(J mesh | grep -c 'Gruss aus NRW')"
t "Scope vor dem Senden" "scope 41ae210f0a1853eb1a49a346222d4fcc" "$(awk '/ scope /{s=$0} / FUNK 1 /{print s; exit}' $LOG)"
echo 'rx @lokal: @lokal: getarnt' > $FIFO; echo 'rx <script>x</script>: <img src=x>: "},{"' > $FIFO; sleep 1
t "fremdes @lokal entschaerft" '"node": "lokal", "name": "lokal", "text": "getarnt"' "$(J mesh)"
t "Anfuehrungszeichen bleiben Text" 'gut' "$(J mesh | python3 -c 'import json,sys; m=json.load(sys.stdin)["list"][-1]; print("gut" if m["text"]=="\"},{\"" and m["node"]=="<script>x</script>" else m)')"
t "Status" '"region": "de(-nw)?"' "$(J status)"
echo "roh 1541a4d742$(printf '%040d' 1)" > $FIFO; echo "roh 1581a4d74542$(printf '%040d' 2)" > $FIFO; echo "roh 1541a4d742$(printf '%040d' 3)" > $FIFO; sleep 11
t "Repeater nur einmal, laengerer Name" '^a4d745 3$' "$(J status | python3 -c 'import json,sys; print(*[f"{h["id"]} {h["n"]}" for h in json.load(sys.stdin)["heard"] if h["id"].startswith("a4d7")])')"
t "Empfangsverstaerker" '"rx_amp": true' "$(J status)"
t "Status ohne PIN und Adressbuch" '^0$' "$(J status | grep -ciE '"pin"|contact_names')"
t "Skript-Pruefsummen" '^0$' "$(python3 "$(dirname "$0")/csp.py" --check >/dev/null; echo $?)"
t "unbekannter Bereich" '"bad"' "$(U '{"area":"mesh7","name":"Bob","text":"x","client":"e1"}')"
t "fremder Kanal bleibt draussen" '^0$' "$(grep -c 'gehoert nicht' <<<"$M")"
for i in $(seq 1 60); do echo "rx N: Nr $i" ; done > $FIFO; sleep 3
t "hoechstens 50" '^50$' "$(J mesh | python3 -c 'import json,sys; print(len(json.load(sys.stdin)["list"]))')"
for i in $(seq 40); do F=$(J status | python3 -c 'import json,sys; f=json.load(sys.stdin)["fun"]; print(f.get("dm"), f.get("open"), f.get("other"))'); [ "$F" = "2 1 1" ] && break; sleep 2; done
t "Verworfenes gezaehlt: 2 direkt, 1 in Public, 1 aus weiterem Kanal" '^2 1 1$' "$F"
t "Direktnachricht steht nirgends" '^0$' "$(for a in local domain mesh mesh1 status; do J $a; done | grep -c geheim)"
t "Seite nach allem noch da" "<title>Shoutbox" "$(C http://$A/)"
echo "$ok ok, $bad Fehler"; [ $bad = 0 ]
