#!/bin/sh
# upgrade_rescue.sh <pid>: Netz fuer den Fall, dass sysupgrade abbricht.
#
# Vor dem Flashen stoppt upgrade.d Netz und WLAN, download.d vorher micrond,
# cron und weitere Dienste. Dann ersetzt sich der Autoupdater (oder flash) per
# exec durch sysupgrade. Bricht das ab (Sichern der Einstellungen scheitert,
# ubus antwortet nicht), ist niemand mehr da, der abort.d aufruft: Der Knoten
# laeuft, ist aber ohne Netz, Jobs und Watchdog, bis jemand den Stecker zieht.
#
# Dieses Skript startet upgrade.d/20neanderfunk-hotfix losgeloest. <pid> ist
# der Autoupdater, unter derselben PID laeuft danach sysupgrade. Endet er und
# ist PID 1 weiter procd, wird nicht geflasht: dann abort.d.
#
# Geschrieben wird erst, wenn procd sich durch upgraded ersetzt hat (stage2).
# Daran erkennt das Skript den Ernstfall und beendet sich, sonst hielte es
# /overlay fest. Auch TERM beendet es (stage2 schickt es an alle), deshalb kein
# Trap darauf. HUP und INT ignorieren: Die Sitzung, aus der jemand den
# Autoupdater startet, reisst mit dem Netz ab.
trap '' HUP INT
exec < /dev/null > /dev/null 2>&1
cd /

pid="$1"
case "$pid" in ''|1|*[!0-9]*) exit 1 ;; esac

FLASHMARK=/tmp/hotfix.autoupdater-flashing

# PID 1 noch procd? Sonst wird geflasht.
still_procd() {
	local c=''
	read -r c < /proc/1/comm
	[ "$c" = procd ] || exit 0
}

image='' n=0
while [ -d "/proc/$pid" ] ; do
	still_procd
	# das Image, letztes Argument von sysupgrade, laege sonst weiter im RAM.
	# cmdline statt comm: bei Skripten steht dort unter OpenWrt 19.07 nur "sh".
	# "/sbin/", weil auch die Mirror-Adressen des Autoupdaters auf
	# "/sysupgrade" enden koennen.
	if [ -z "$image" ] ; then
		image="$(tr '\0' '\n' < "/proc/$pid/cmdline" | sed -n '\#^/sbin/sysupgrade$#,$p' | tail -n 1)"
	fi
	sleep 2
	n=$((n + 1))
	# nach 20 min haengt es
	if [ "$n" -ge 600 ] ; then
		kill "$pid"
		sleep 2
		kill -9 "$pid"
		break
	fi
done

n=0
while [ "$n" -lt 15 ] ; do
	still_procd
	sleep 2
	n=$((n + 1))
done
still_procd

# schon aufgeraeumt (der Autoupdater selbst, wenn schon das exec scheitert)
[ -e "$FLASHMARK" ] || exit 0

logger -t neanderfunk-hotfix -p 3 "sysupgrade aborted without flashing, starting services again (abort.d)"
case "$image" in
	/tmp/*) rm -f "$image" ;;
esac
for s in /usr/lib/autoupdater/abort.d/* ; do
	[ -f "$s" ] && [ -x "$s" ] && "$s"
done
exit 0
