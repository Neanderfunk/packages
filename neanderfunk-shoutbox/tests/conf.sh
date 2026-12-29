#!/bin/bash
# conf.sh <ssh-Skript> <USB-Geraet>: Vorgaben, site.conf und uci auf einer Test-VM, deren USB-Geraet
# (board.py an QEMUs usb-serial) sich als FTDI-Wandler meldet, also nicht von selbst gefragt wird.
# Aendert site.json und /etc/config/shoutbox, stellt beides am Ende zurueck.
SSH="sh $1" DEV=$2 ok=0 bad=0
t() { if grep -qE -- "$2" <<< "$3"; then ok=$((ok+1)); echo "ok   $1"; else bad=$((bad+1)); echo "FEHLER $1: erwartet $2, bekam: ${3:0:300}"; fi; }
# $1 = Inhalt des Abschnitts shoutbox (Lua) oder nil, $2 = uci-Befehle
lauf() {
	$SSH "lua -e 'local j = require(\"jsonc\"); local f = io.open(\"/tmp/site.orig\"); local s = j.parse(f:read(\"*a\")); s.shoutbox = $1
		local o = io.open(\"/lib/gluon/site.json\", \"w\"); o:write(j.stringify(s)); o:close()'
	cp /tmp/shoutbox.orig /etc/config/shoutbox; $2
	uci commit shoutbox; /lib/gluon/upgrade/830-neanderfunk-shoutbox; /etc/init.d/shoutbox restart; sleep 5
	echo \"aktiv=\$(ls /tmp/shoutbox/active 2>/dev/null) dienst=\$(ps w | grep -c '[s]houtboxd.uc') auf=\$(uci show firewall | grep -c 'shoutbox.*=rule')
offen=\$(ls -l /proc/[0-9]*/fd 2>/dev/null | grep -c $DEV)\"
	tr -d '\n\t' < /tmp/shoutbox/state.json 2>/dev/null; echo; tr '\0' '\n' < /proc/\$(ps w | grep '[s]houtboxd.uc' | head -1 | awk '{print \$1}')/environ 2>/dev/null | grep SB_"
}
$SSH 'cp /lib/gluon/site.json /tmp/site.orig; uci -q revert shoutbox; cp /etc/config/shoutbox /tmp/shoutbox.vorher'
$SSH 'cat > /tmp/shoutbox.orig' < "$(dirname "$0")/../files/etc/config/shoutbox"
C='{channels={"#eins/de-nw/10","#zwei"},gap=45}'
r=$(lauf nil :);                     t "ohne Abschnitt: an" 'aktiv=/tmp/shoutbox/active dienst=1' "$r"; t "Firewall offen" 'auf=4$' "$r"; t "ohne Abschnitt: keine Kanaele" 'SB_CHANNEL=$' "$r"; t "ohne Kanaele: USB zu" 'offen=0' "$r"
r=$(lauf "$C" :);                    t "Kanaele aus der site.conf" 'SB_CHANNEL=#eins/de-nw/10 #zwei$' "$r"; t "Abstand aus der site.conf" 'SB_GAP=45' "$r"; t "fremder USB-Wandler bleibt zu" 'offen=0' "$r"
r=$(lauf '{companion={name_prefix="MUSTER-",region="musterregion"}}' :); t "Namensanfang aus der site.conf" 'SB_COMPANION=.*"name": *"MUSTER-[0-9a-f]{4}"' "$r"; t "Region aus der site.conf" 'SB_COMPANION=.*"region": *"musterregion"' "$r"
r=$(lauf nil :);                     t "ohne Angabe: DE-FF-, keine Region" 'SB_COMPANION=.*"name": *"DE-FF-[0-9a-f]{4}"' "$r"; t "Region leer" 'SB_COMPANION=.*"region": *""' "$r"
D="uci set shoutbox.main.device=$DEV"
r=$(lauf "$C" "$D");                 t "Geraet fest eingetragen: offen" 'offen=[1-9]' "$r"; t "Kanaele da" '"name": "#eins"' "$r"
r=$(lauf "$C" "$D; uci set shoutbox.main.usb=0"); t "usb=0: USB zu" 'offen=0' "$r"; t "usb=0: Shoutbox an" 'aktiv=/tmp/shoutbox/active dienst=1' "$r"
r=$(lauf "$C" "uci set shoutbox.main.gap=90; uci add_list shoutbox.main.channel=#drei"); t "uci vor site.conf" 'SB_CHANNEL=#drei SB_|SB_CHANNEL=#drei$' "$r"; t "uci-Abstand" 'SB_GAP=90' "$r"
r=$(lauf "$C" "uci set shoutbox.main.enabled=0"); t "uci aus: Dienst aus" 'aktiv= dienst=0' "$r"; t "uci aus: Firewall zu" 'auf=0$' "$r"
r=$($SSH 'gluon-reconfigure >/dev/null 2>&1; uci -q get shoutbox.main.enabled; /etc/init.d/shoutbox start; sleep 3; ps w | grep -c "[s]houtboxd.uc"'); t "bleibt nach gluon-reconfigure aus" '^0 0' "$(tr '\n' ' ' <<< "$r")"
r=$(lauf '{enabled=false}' :);       t "site.conf aus" 'dienst=0' "$r"
r=$(lauf '{enabled=false}' "uci set shoutbox.main.enabled=1"); t "site.conf aus, uci an" 'dienst=1' "$r"
r=$(lauf "$C" "$D; touch /etc/config/update-location-gps; uci set update-location-gps.settings=settings; uci set update-location-gps.settings.enabled=1"); t "GPS am USB: an, USB zu" 'aktiv=/tmp/shoutbox/active dienst=1' "$r"; t "GPS am USB: nicht geoeffnet" 'offen=0' "$r"
$SSH 'uci revert update-location-gps; cp /tmp/site.orig /lib/gluon/site.json; cp /tmp/shoutbox.vorher /etc/config/shoutbox; /lib/gluon/upgrade/830-neanderfunk-shoutbox; /etc/init.d/shoutbox restart'
echo "$ok ok, $bad Fehler"; [ $bad = 0 ]
