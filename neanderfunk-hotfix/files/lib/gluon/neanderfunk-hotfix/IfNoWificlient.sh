#!/bin/sh
# check_disabled() - see common.sh (uci key hotfix.no_wifi_clients.disabled)
. /lib/gluon/neanderfunk-hotfix/common.sh

# autoupdater_busy() statt der alten /tmp/autoupdate.lock: die Datei legt
# niemand an (siehe common.sh), der Schutz war also wirkungslos. Praktisch
# fiel das nicht auf, weil der Autoupdater micrond ohnehin stoppt - aber ein
# Guard, der nichts tut, soll hier nicht stehenbleiben.
autoupdater_busy && exit 0
check_disabled no_wifi_clients && exit 0
# nothing at all within the first hotfix.settings.check_uptime_min minutes
checks_ok || exit 0

cliifs=$(/usr/sbin/brctl show | sed -n -e '/^br-client[[:space:]]/,/^\S/ { /^\(br-client[[:space:]]\|\t\)/s/^.*\t//p }' | grep -v "bat0\|eth\|local-port" | tr '\n' ' ')

# Bedient ueberhaupt ein AP? Jedes client_radioN und owe_radioN (das OWE-BSS
# von Gluon, das ssid-changer mitschaltet), nicht fest radio0-2, und
# "disabled" in jeder Schreibweise, die netifd annimmt (nf_true, common.sh).
APoff=1
for s in $(uci -q show wireless | sed -nE 's/^wireless\.((client|owe)_radio[0-9]+)=wifi-iface$/\1/p'); do
  r=$(uci -q get wireless.$s.device)
  nf_true "$(uci -q get wireless.$r.disabled)" && continue
  nf_true "$(uci -q get wireless.$s.disabled)" && continue
  APoff=0
done

[ "$APoff" -eq "1" ] && exit 0
C_MACS=""
for if in $cliifs; do
  # NB: ${C_MACS}, nicht ${C_MACs}. Mit dem Tippfehler wurde ueberschrieben
  # statt angehaengt, es zaehlte also nur das letzte Interface. Ein Knoten
  # mit Clients auf 2.4 GHz, aber keinen auf 5 GHz sah dann clientlos aus und
  # bekam nach 4 Runden einen WLAN-Restart (der die Clients rauswarf, die er
  # hatte).
  C_MACS=${C_MACS}$(iw dev $if station dump | grep ^Station | cut -d ' ' -f 2)
 done

if [ -z "$C_MACS" ] ; then
  # nur eskalieren auf einem Knoten, der seit dem Boot mindestens einmal Clients hatte
  if [ -f /tmp/hotfix.wificlients-seen ] && [ "$(strike /tmp/hotfix.wificlients-gone)" -ge 4 ] ; then
    autoupdater_busy && exit 0
    if ! uptime_ok ; then
      # melden, aber das WLAN noch nicht anfassen; die Strikes bleiben, der
      # Restart kommt also im ersten Run nach hotfix.settings.reboot_uptime_min
      no_action_yet "[no_wifi_clients] wireless stations disappeared for long"
      exit 0
    fi
    # Gemeinsame Sperre, siehe common.sh. Wird sie nicht frei, bleibt alles
    # stehen wie es ist - besonders der seen-Marker und die Strikes, sonst
    # waere der Check entwaffnet, ohne dass etwas geschehen ist.
    if ! wifi_lock ; then
      logger -s -t "hotfix-IfNoWificlient" -p 5 "[no_wifi_clients] wireless stations disappeared for long, but another check is already restarting wifi - retrying next run"
      exit 0
    fi
    logger -s -t "hotfix-IfNoWificlient" -p 5 "[no_wifi_clients] wireless stations disappeared for long, restarting Wifi"
    rm -f /tmp/hotfix.wificlients-seen 2>/dev/null
    unstrike /tmp/hotfix.wificlients-gone
    wifi down
    killall hostapd >/dev/null 2>&1
    rm -f /var/run/wifi-*.pid >/dev/null 2>&1
    # Kein "wifi config" zwischen down und up: das erkennt unter OpenWrt 23.05
    # neue Radios und macht dabei "uci commit wireless" - samt offener
    # Laufzeit-Aenderungen (Offline-SSID, ap-timer). Fuer den Neustart unnoetig.
    wifi up
    wifi_unlock
  fi
else
  touch /tmp/hotfix.wificlients-seen
  unstrike /tmp/hotfix.wificlients-gone
fi

