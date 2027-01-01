#!/bin/sh
# nf_running()/nf_count(): Prozesssuche, die sich selbst nie findet.
# Aus neanderfunk-common, siehe dort die Begruendung.
. /lib/gluon/neanderfunk/proc.sh
. /lib/gluon/neanderfunk/reboot.sh
# Woechentlicher Reboot, ueber die fruehen Morgenstunden verteilt, damit nicht
# die ganze Flotte im selben Moment zurueckkommt. Von micrond gestartet,
# siehe /usr/lib/micron.d/weeklyreboot.

# tr -dc, nicht "sed 's/[^[:digit:]]//g'": sed arbeitet zeilenweise und
# haengt nach jeder Zeile wieder einen Zeilenumbruch an, und head -c zaehlt
# Bytes, diese Zeilenumbrueche frassen also von den vier Zeichen. An einem
# Knoten gemessen zog die alte Pipeline Werte wie "72\n0", "\n58", "6\n6",
# "08", "25". Die Verzoegerung war deshalb stark zu sehr kurzen Werten
# verschoben, und ein guter Teil der Flotte rebootete binnen einer Minute
# nach 03:15: genau die Thundering Herd, die diese Zufallsverteilung
# verhindern soll. tr kennt keine Zeilen und lieferte in 50 von 50 Zuegen
# vier Ziffern, gleichverteilt ueber 0..9999 Sekunden (etwa 2 h 46 min).
#
# Kein Entropie-Problem, haveged spielt also keine Rolle: /dev/urandom ist
# ein CSPRNG und seine Bytes waren immer in Ordnung, die Textverarbeitung
# hat sie verstuemmelt.
DELAYTIME=$(tr -dc '0-9' < /dev/urandom | head -c4)
case "$DELAYTIME" in
	''|*[!0-9]*) DELAYTIME=3600 ;;
esac

# Den ntp-Marker VOR der Verzoegerung ansehen: Es zaehlt, ob die Uhr gestellt
# war, als der Cron feuerte. Kommt ntp erst waehrend des sleep, war "Donnerstag
# 03:15" trotzdem die falsche Zeit nach dem Boot (die meisten Knoten haben
# keine RTC), und ein Reboot darauf koennte sich nach jedem Boot wiederholen.
clock_synced=0
[ -f /tmp/weeklyreboot.clock-synced ] && clock_synced=1

logger -s -t "neanderfunk-weeklyreboot" -p 5 "scheduled reboot in $DELAYTIME seconds"
sleep "$DELAYTIME"
logger -s -t "neanderfunk-weeklyreboot" -p 5 "scheduled reboot in 5 seconds"
sleep 5

# Laeuft gerade ein Autoupdater?
#
# Dieser Guard pruefte frueher auf /tmp/autoupdate.lock, eine Datei, die im
# ganzen Oekosystem niemand anlegt; er konnte also nie greifen. Auf das
# Vorhandensein des echten Locks zu pruefen, waere genauso falsch:
# /var/lock/autoupdater.lock bleibt nach jedem Lauf liegen (auf einem Knoten
# liegt sie gerade da, 0 Bytes), der Test waere also dauerhaft wahr, und es
# kaeme nie wieder ein woechentlicher Reboot. Nur das Nehmen des Locks
# beantwortet die Frage.
#
# Hier zaehlt das mehr als bei den anderen Checks: Das sleep oben laeuft bis zu
# 2,7 Stunden, und ein Job, den micrond schon geforkt hat, laeuft weiter, auch
# nachdem der Autoupdater micrond vor dem Download stoppt. Ein Reboot in einen
# laufenden Flash macht den Knoten zum Brick.
# Zwei Guards, weil sie verschiedene Phasen abdecken und keiner ein weiteres
# Paket installiert braucht:
#
#   flock   deckt die Download- und Pruefphase sicher ab. Der Autoupdater ruft
#           /sbin/sysupgrade per exec auf, statt es zu forken (sein Binary
#           enthaelt den String "failed to call sysupgrade", den man nach
#           einem gescheiterten exec ausgibt); ob der Lock bis in den Flash
#           ueberlebt, haengt also an FD_CLOEXEC, darauf ist kein Verlass.
#   pgrep   deckt den Flash selbst auf jeden Fall ab. sysupgrade ist ein
#           Shell-Skript, und busybox nennt einen solchen Prozess
#           {sysupgrade}, pgrep findet ihn also; an einem Knoten mit einem
#           Testskript geprueft.
#
# Beide schlagen sicher fehl: Im Zweifel laesst das hier den Reboot aus. Ein
# ausgelassener woechentlicher Reboot kostet nichts, ein Reboot in einen
# laufenden Flash macht den Knoten zum Brick.
autoupdater_running() {
	if command -v flock >/dev/null 2>&1 ; then
		# Exit 0 heisst, der Lock war frei, kein Autoupdater haelt ihn
		flock -n /var/lock/autoupdater.lock true 2>/dev/null || return 0
	fi
	nf_running autoupdater && return 0
	nf_running sysupgrade  && return 0
	return 1
}

uptime_s="$(sed 's/\..*//g' /proc/uptime)"

# Nicht direkt nach einem Boot. Der Knoten ist gerade hochgekommen, ihn
# wieder zu rebooten bringt nichts. Hier geprueft statt am Anfang, weil die
# Verzoegerung oben bis zu 2,7 Stunden betragen kann und die Uptime zum
# Zeitpunkt des Reboots zaehlt.
if [ "$uptime_s" -le 3600 ] ; then
	logger -s -t "neanderfunk-weeklyreboot" -p 5 "booted less than an hour ago, skipping this week's reboot"
	exit 0
fi

# Ist die Cron-Zeit ueberhaupt aussagekraeftig?
#
# Ohne RTC stellt sysfixtime die Uhr beim Boot auf die neueste mtime unter
# /etc (direkt nach einem frischen Flash liegt die nahe der Build-Zeit). Ein
# Knoten, dessen Uhr so an einem Donnerstag gegen 02:00 startet, erreicht
# "15 3 * * 4" etwa eine Stunde nach jedem Boot und rebootet wieder, fuer
# immer. Aus dem Feld gemeldet.
#
# So ein Knoten soll trotzdem regelmaessig neu starten, nur nicht nach dem
# Wochentag: Der Cron feuert so oder so einmal pro (falscher) Woche, sieben
# Tage Uptime zu verlangen macht daraus also einen echten woechentlichen
# Reboot statt eines stuendlichen Loops.
#
# Der Marker kommt aus unserem /etc/hotplug.d/ntp-Handler und liegt in /tmp,
# muss also nach jedem Boot neu verdient werden. Absichtlich kein Fallback
# nach dem Muster "die Uhr steht weit hinter der Build-Zeit": Auf einem
# Knoten, der monatelang ohne ntp laeuft, traegt sysfixtime die falsche Uhr
# ueber die neueste Datei-mtime weiter, dieser Test bestuende also irgendwann
# und braechte den Loop zurueck.
if [ "$clock_synced" = 0 ] ; then
	if [ "$uptime_s" -le 604800 ] ; then
		logger -s -t "neanderfunk-weeklyreboot" -p 5 \
			"clock was not set by ntp when the job started and uptime only $((uptime_s / 3600))h - waiting for 7 days instead of the weekday"
		exit 0
	fi
	logger -s -t "neanderfunk-weeklyreboot" -p 5 \
		"clock was not set by ntp when the job started, but uptime is $((uptime_s / 86400)) days - rebooting on uptime"
fi

if autoupdater_running ; then
	logger -s -t "neanderfunk-weeklyreboot" -p 5 "autoupdater is running, skipping this week's reboot"
	exit 2
fi

# Geordnet herunterfahren, und hart, wenn das Geraet nach 150 s noch laeuft. Ein
# haengendes Stop-Skript beendet procd nach 15 s selbst (rcS.c), der Reboot
# dauerte damit 40 bis 51 s (MT7621, ath79). Der Rueckfall ist fuer den Rest: ein
# Prozess, der sich auch mit SIGKILL nicht beenden laesst, oder ein procd, das
# nicht reagiert. micrond hat kein Stop-Skript, dieses hier laeuft also weiter,
# bis procd zum Schluss alle Prozesse per Signal beendet. Dann wird nichts mehr
# erzwungen.
reboot
sleep 150 || exit 0
nf_reboot_log "[weeklyreboot] orderly reboot still hanging after 150s"
nf_reboot_hard
