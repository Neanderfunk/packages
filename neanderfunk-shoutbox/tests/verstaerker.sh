#!/bin/bash
# verstaerker.sh <ssh-Skript> <Board-Log> <Steuer-FIFO>: Sendeleistung je Board. Das nachgebildete Modul gibt
# sich nacheinander als jedes Board mit Verstaerker aus, dazu welche ohne. Vorher wie bei einrichten.sh.
SSH="sh $1" LOG=$2 CTL=$3 ok=0 bad=0
# $1 = gewuenschte Leistung, $2 = Leistung im Modul, $3 = kennt txgain, $4 = Protokoll, $5 = Name, $6 = erwartet ("" = nichts geschrieben)
t() {
	N=$(wc -l < "$LOG"); echo "modell $2 $3 $4 $5" > "$CTL"
	$SSH "uci set shoutbox.companion.tx=$1; uci commit shoutbox; /etc/init.d/shoutbox restart; for i in \$(seq 15); do sleep 1; grep -q '\"radio\": \"ok\"' /tmp/shoutbox/state.json 2>/dev/null && break; done" < /dev/null
	F=$(tail -n +$((N+1)) "$LOG" | sed -n 's/.*FLASH tx //p' | tr '\n' ' ')
	G=$(tail -n +$((N+1)) "$LOG" | grep -c 'cmd 22 ')
	if [ "$F" = "${6:+$6 }" ] && [ "$G" -ge 1 ]; then ok=$((ok+1)); echo "ok   $5 (Protokoll $4): $1 -> ${6:-unveraendert}"
	else bad=$((bad+1)); echo "FEHLER $5 (Protokoll $4): $1 -> '$F', erwartet '$6', Abfragen $G"; fi
}
$SSH 'cp /etc/config/shoutbox /tmp/shoutbox.vorher; uci -q delete shoutbox.companion; uci set shoutbox.companion=companion' < /dev/null
t 22 10 0 14 "Heltec V4 TFT" 14
t 22 10 0 14 "Heltec V4.3 OLED" 14
t 22 10 0 14 "Heltec V4 R8 TFT" 14
t 22 9 0 14 "Heltec T096" 13
t 22 9 0 14 "Heltec Tracker V2" 13
t 22 12 0 14 "Heltec Tower V2" 16
t 22 5 0 14 "Meshnology W12" 10
t 22 7 0 14 "Station G2" 6
t 22 7 1 14 "Station G3 ESP32" 9
t 22 22 0 14 "LilyGo T-Beam 1W" 12
t 22 22 0 14 "RAK 3401" 17
t 22 22 0 14 "Meshadventurer" 16
t 22 20 0 14 "Ikoka Handheld E22 30dBm (Xiao_nrf52)" 16
t 22 20 0 14 "Ikoka Stick-E22-30dBm (Xiao_nrf52)" 16
t 22 9 0 14 "Ikoka Nano-E22-33dBm (Xiao_nrf52)" 1
t 22 20 1 14 "Seeed Wio Tracker L1" 8
t 22 20 0 13 "Seeed Wio Tracker L1" 8
# Ohne Verstaerker und unterhalb der Grenze bleibt es beim gewuenschten Wert
t 22 20 0 14 "Seeed Wio Tracker L1" 22
t 22 20 0 14 "Ikoka Stick-E22-22dBm (Xiao_nrf52)" 22
t 22 20 0 14 "Heltec V3" 22
t 22 20 0 14 "LilyGo T-Beam" 22
t 22 20 0 14 "RAK 4631" 22
t 12 14 0 14 "Heltec V4 TFT" 12
t 16 14 0 14 "Heltec V4 TFT" ""
$SSH 'cp /tmp/shoutbox.vorher /etc/config/shoutbox; /etc/init.d/shoutbox restart' < /dev/null
echo "$ok ok, $bad Fehler"; [ $bad = 0 ]
