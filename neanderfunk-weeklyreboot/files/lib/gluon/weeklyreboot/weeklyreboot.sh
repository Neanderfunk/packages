#!/bin/sh
# nf_running()/nf_count(): Prozesssuche, die sich selbst nie findet.
# Aus neanderfunk-common, siehe dort die Begruendung.
. /lib/gluon/neanderfunk/proc.sh
# Woechentlicher Reboot, verteilt ueber die fruehen Morgenstunden, damit nicht
# alle Knoten im selben Moment zurueckkommen. Gestartet von micrond, siehe
# /usr/lib/micron.d/weeklyreboot.

# tr -dc, nicht "sed 's/[^[:digit:]]//g'": sed arbeitet zeilenweise und haengt
# hinter jeder Zeile wieder einen Zeilenumbruch an, und head -c zaehlt Bytes;
# diese Zeilenumbrueche frassen also von den vier Zeichen. An einem Knoten
# gemessen zog die alte Pipeline Werte wie "72\n0", "\n58", "6\n6", "08",
# "25". Die Verzoegerung war deshalb stark zu sehr kurzen Werten verschoben,
# und ein guter Teil der Knoten rebootete binnen einer Minute nach 03:15,
# genau die Herde, die diese Zufallsverteilung verhindern soll. tr kennt
# keine Zeilen und lieferte in 50 von 50 Zuegen vier Ziffern, gleichverteilt
# ueber 0..9999 Sekunden (etwa 2h46).
#
# Kein Entropie-Problem, haveged spielt also keine Rolle: /dev/urandom ist ein
# CSPRNG, und seine Bytes waren immer in Ordnung; die Textverarbeitung hat
# sie verstuemmelt.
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

# Laeuft gerade ein Autoupdater-Run?
#
# Dieser Schutz pruefte frueher auf /tmp/autoupdate.lock, eine Datei, die im
# ganzen Oekosystem niemand anlegt; er konnte also nie anschlagen. Auf die
# Existenz des echten Locks zu pruefen, waere genauso falsch:
# /var/lock/autoupdater.lock bleibt nach jedem Run liegen (auf einem Knoten
# liegt sie gerade da, 0 Bytes), der Test waere also dauerhaft wahr, und es
# gaebe nie wieder einen woechentlichen Reboot. Nur den Lock zu nehmen,
# beantwortet die Frage.
#
# Hier wiegt das schwerer als bei den anderen Checks: Der sleep oben dauert
# bis zu 2,7 Stunden, und ein Job, den micrond schon geforkt hat, laeuft
# weiter, auch wenn der Autoupdater micrond vor dem Download anhaelt. Ein
# Reboot in einen laufenden Flash macht aus dem Knoten einen Brick.
# Zwei Schutzpruefungen, weil sie verschiedene Phasen abdecken und keine ein
# weiteres Paket braucht:
#
#   flock   deckt Download und Pruefung sicher ab. Der Autoupdater ruft
#           /sbin/sysupgrade per exec auf, statt zu forken (sein Binary
#           enthaelt den String "failed to call sysupgrade", den man nach
#           einem gescheiterten exec ausgibt); ob der Lock in den Flash
#           hinein erhalten bleibt, haengt also an FD_CLOEXEC, und darauf
#           ist kein Verlass.
#   pgrep   deckt den Flash selbst in jedem Fall ab. sysupgrade ist ein
#           Shell-Skript, und busybox nennt so einen Prozess {sysupgrade},
#           pgrep findet ihn also; an einem Knoten mit einem Testskript
#           geprueft.
#
# Beide fail-safe: Im Zweifel faellt der Reboot aus. Ein ausgefallener
# Wochen-Reboot kostet nichts, ein Reboot in einen laufenden Flash macht aus
# dem Knoten einen Brick.
autoupdater_running() {
	if command -v flock >/dev/null 2>&1 ; then
		# exit 0 heisst, der Lock war frei, also haelt ihn kein Autoupdater
		flock -n /var/lock/autoupdater.lock true 2>/dev/null || return 0
	fi
	nf_running autoupdater && return 0
	nf_running sysupgrade  && return 0
	return 1
}

uptime_s="$(sed 's/\..*//g' /proc/uptime)"

# Nicht direkt nach einem Boot. Der Knoten ist gerade hochgekommen; ihn noch
# einmal zu rebooten, bringt nichts. Hier statt ganz oben geprueft, weil die
# Verzoegerung oben bis zu 2,7 Stunden dauern kann und die Uptime zum
# Zeitpunkt des Reboots zaehlt.
if [ "$uptime_s" -le 3600 ] ; then
	logger -s -t "neanderfunk-weeklyreboot" -p 5 "booted less than an hour ago, skipping this week's reboot"
	exit 0
fi

# Ist die Cron-Zeit ueberhaupt aussagekraeftig?
#
# Ohne RTC setzt sysfixtime die Uhr beim Boot auf die neueste mtime unter
# /etc (direkt nach einem frischen Flash liegt die nahe an der Build-Zeit).
# Ein Knoten, dessen Uhr so an einem Donnerstag gegen 02:00 startet, erreicht
# "15 3 * * 4" etwa eine Stunde nach jedem Boot und rebootet wieder, endlos.
# Aus dem Feld gemeldet.
#
# So ein Knoten soll trotzdem regelmaessig neu starten, nur nicht nach dem
# Wochentag: Der Cron feuert so oder so einmal pro (falscher) Woche, sieben
# Tage Uptime zu verlangen, macht daraus also einen echten Wochen-Reboot statt
# einer Stundenschleife.
#
# Der Marker kommt aus unserem Handler in /etc/hotplug.d/ntp und liegt in
# /tmp, muss also nach jedem Boot neu verdient werden. Bewusst kein Fallback
# nach dem Muster "die Uhr steht weit hinter der Build-Zeit": Auf einem
# Knoten, der monatelang ohne ntp laeuft, traegt sysfixtime die falsche Uhr
# ueber die neueste Datei-mtime weiter, dieser Test wuerde also irgendwann
# bestehen und die Schleife zurueckbringen.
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

reboot
