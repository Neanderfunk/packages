#!/bin/sh
# nf_running()/nf_count(): Prozesssuche, die sich selbst nie findet.
# Aus neanderfunk-common, siehe dort die Begruendung.
. /lib/gluon/neanderfunk/proc.sh
. /lib/gluon/neanderfunk/reboot.sh
# Gemeinsame Helfer fuer die Checks von neanderfunk-hotfix. Wird gesourct,
# nicht ausgefuehrt.
#
# Jeder einzelne Check laesst sich auf einem Knoten abschalten:
#     uci set hotfix.<check>.disabled='1' ; uci commit hotfix
# Der Name <check> steht im Grund, der vor einem Reboot oder WLAN-Restart
# geloggt wird. Wer einen Knoten mit `logread -f` beobachtet, liest also
# direkt im Syslog, welchen Schluessel er setzen muss, wenn ein Check bei ihm
# False Positives liefert. `uci show hotfix` listet alle verfuegbaren Namen.
#
# Wie lange nach dem Boot kein Check den Knoten rebooten darf (Minuten,
# Vorgabe 60):
#     uci set hotfix.settings.reboot_uptime_min='90' ; uci commit hotfix
# Laesst sich fuer die ganze Community aus der site.conf vorgeben, siehe
# /lib/gluon/upgrade/500-neanderfunk-hotfix und die README des Pakets.

# --- Konfiguration einmal je Lauf -------------------------------------------
#
# Jeder uci-Aufruf ist ein eigener Prozess, und auf Geraeten mit 64 MB kommt
# jeder Prozessstart aus dem Flash: der Datei-Cache haelt dort nichts ueber
# eine Minute (Archer C25, 12.09.2026: ein Lauf healthcheck.sh startete rund
# 500 Prozesse und brauchte 25 s). Deshalb einmal "uci show hotfix" und die
# Werte ohne Unterprozess daraus lesen - das Ergebnis steht in $NF_VAL statt
# auf stdout, weil eine Kommandosubstitution selbst wieder ein Prozess waere.
# Gleiche Helfer wie in neanderfunk-linkcheck, bewusst dupliziert (die Pakete
# haengen nicht voneinander ab).
NF_UCI_hotfix="$(uci -q show hotfix 2>/dev/null)"

# nf_uci_get <uci-show-Text> <paket.sektion.option>: setzt NF_VAL, Rueckgabe 1
# wenn die Option fehlt oder leer ist
nf_uci_get() {
	local line oldifs="$IFS" noglob=''
	case "$-" in *f*) noglob=1 ;; esac
	set -f
	IFS='
'
	NF_VAL=''
	for line in $1 ; do
		case "$line" in
			"$2="*)
				NF_VAL="${line#*=}"
				NF_VAL="${NF_VAL#\'}"
				NF_VAL="${NF_VAL%\'}"
				break
				;;
		esac
	done
	IFS="$oldifs"
	[ -n "$noglob" ] || set +f
	[ -n "$NF_VAL" ]
}

# nf_minutes <option> <vorgabe>: hotfix.settings.<option> als Minutenzahl in
# NF_VAL, unset oder nicht numerisch ergibt die Vorgabe
nf_minutes() {
	nf_uci_get "$NF_UCI_hotfix" "hotfix.settings.$1"
	case "$NF_VAL" in
		''|*[!0-9]*) NF_VAL="$2" ;;
	esac
}

# Sekunden seit dem Boot in NF_UP, ohne sed
nf_uptime() {
	read -r NF_UP _ < /proc/uptime
	NF_UP="${NF_UP%.*}"
}

# uci-Booleans wie get_bool von OpenWrt (/lib/functions.sh) und netifd:
# nf_true/nf_false <wert> nehmen 1/true/yes/on/enabled und
# 0/false/no/off/disabled. Alles andere ist keins von beiden.
nf_true() {
	case "$1" in 1|true|yes|on|enabled) return 0 ;; esac
	return 1
}
nf_false() {
	case "$1" in 0|false|no|off|disabled) return 0 ;; esac
	return 1
}

# wahr, wenn der genannte Check auf diesem Knoten abgeschaltet ist
check_disabled() {
	nf_uci_get "$NF_UCI_hotfix" "hotfix.$1.disabled" && nf_true "$NF_VAL"
}

# Mindest-Uptime in Sekunden, bevor ein Check rebooten darf; fehlt der Wert
# oder ist er keine Zahl, gelten die 60 Minuten, die frueher hardcoded waren
reboot_uptime_limit() {
	nf_minutes reboot_uptime_min 60
	echo $((NF_VAL * 60))
}

# wahr, sobald der Knoten alt genug ist, dass ein Check auf seinen Befund
# REAGIEREN darf: Reboot, WLAN-Restart, jeder Neuaufbau des Netzes. Unter
# diesem Limit laeuft ein Check trotzdem und loggt; siehe no_action_yet().
uptime_ok() {
	nf_minutes reboot_uptime_min 60
	nf_uptime
	[ "$NF_UP" -gt "$((NF_VAL * 60))" ]
}

# Mindest-Uptime in Sekunden, bevor ein Check ueberhaupt laeuft (Minuten,
# Vorgabe 5):
#     uci set hotfix.settings.check_uptime_min='10' ; uci commit hotfix
# Direkt nach dem Boot ist das Netz oft noch nicht da, und ein Check, der dann
# anschlaegt, meldete nur ein Problem, das keins ist. Unter diesem Limit
# laeuft nichts und wird nichts geloggt.
check_uptime_limit() {
	nf_minutes check_uptime_min 5
	echo $((NF_VAL * 60))
}

# wahr, sobald der Knoten alt genug ist, dass die Checks ueberhaupt laufen
checks_ok() {
	nf_minutes check_uptime_min 5
	nf_uptime
	[ "$NF_UP" -gt "$((NF_VAL * 60))" ]
}

# Loggen, dass ein Check etwas gefunden hat, aber noch nicht darauf reagiert.
# Zwischen check_uptime_min und reboot_uptime_min laufen die Checks und
# melden, sie rebooten nur nicht, starten das WLAN nicht neu und fassen das
# Netz auch sonst nicht an. Wer direkt nach dem Boot `logread -f` beobachtet,
# sieht also den Befund, ohne dass der Knoten in ein Netz eingreift, das sich
# noch setzt.
no_action_yet() {
	# $1: the finding, already carrying its [check] tag
	logger -s -t "neanderfunk-hotfix" -p 5 "$1 - no action taken, uptime below hotfix.settings.reboot_uptime_min ($(($(reboot_uptime_limit) / 60))min)"
}

# Manche Fehler duerfen reboot_uptime_min nicht abwarten. Ein Check, der hier
# steht, reagiert, sobald er anschlaegt, egal bei welcher Uptime:
#
#   kernel_bug  "Kernel bug detected" ist ein BUG()/Oops. gluon#680 berichtet,
#               dass danach "any invocation of ip, ifconfig, brctl, batctl etc
#               will result in a stuck system" - keine Selbstheilung, nur ein
#               Reboot hilft. Fuer uns schlimmer: Unsere anderen Checks rufen
#               genau diese Tools auf, ein Knoten in diesem Zustand schafft es
#               also womoeglich nicht einmal, etwas zu melden. Eine Stunde
#               Warten bringt nichts und kostet eine Stunde toten Knoten.
#
# Alles andere behaelt den Hold-off bewusst:
#   ath_malloc, ksoftirqd_malloc  kann auf kleinen Geraeten ein voruebergehendes
#               OOM *waehrend des Boots* sein (OpenWrt-Forum zu "ath: skbuff
#               alloc of size ... failed": "could be OOM during peak mem
#               consumption while booting, but it may look ok later on").
#               Sofort zu reagieren, schickte einen 32-MiB-Knoten bei jedem
#               Boot in eine Reboot-Schleife. Beides kehrt ausserdem wieder
#               (im Freifunk-Forum alle 5 bis 10 Sekunden ein page allocation
#               failure), eine verzoegerte Reaktion greift also trotzdem, und
#               der Knoten humpelt, statt sofort zu sterben.
#   load        direkt nach dem Boot ist die Last berechtigt hoch, und der
#               15-Minuten-Durchschnitt ist erst aussagekraeftig, wenn der
#               Knoten eine Weile laeuft.
#
# Je Knoten in beide Richtungen aenderbar:
#     uci set hotfix.load.immediate='1'      ; uci commit hotfix
#     uci set hotfix.kernel_bug.immediate='0' ; uci commit hotfix
acts_immediately() {
	local v
	nf_uci_get "$NF_UCI_hotfix" "hotfix.$1.immediate"
	v="$NF_VAL"
	nf_true "$v" && return 0
	nf_false "$v" && return 1
	case "$1" in
		kernel_bug) return 0 ;;
	esac
	return 1
}

# Fehlschlaege hintereinander zaehlen. strike <praefix> vermerkt einen mehr
# und gibt aus, wie viele es jetzt sind; ein Check liest sich dann als
#     [ "$(strike /tmp/hotfix.gw-gone)" -ge 4 ] && reboot
# statt als handgeschriebene if/elif-Leiter ueber Marker-Dateien .1/.2/.3.
#
# Bewusst eine Marker-Datei je Strike statt einer Zaehlerdatei: Eine
# Zaehlerdatei wird bei jedem Schreiben gekuerzt, und wer in diesem Fenster
# beendet wird, setzt den Zaehler auf null. Genau dieser Fehler liess frueher
# Knoten in neanderfunk-ssid-changer auf der Offline-SSID haengen. Geht hier
# ein Marker verloren, kostet das nur eine Runde.
strike() {
	local n=1
	while [ -e "$1.$n" ] ; do n=$((n + 1)) ; done
	: > "$1.$n"
	echo "$n"
}

# forget all strikes recorded under this prefix. rm nur, wenn es welche gibt:
# der Normalfall ist "keine", bei jedem Lauf und jedem Check.
unstrike() {
	set -- "$1".*
	[ -e "$1" ] || return 0
	rm -f "$@" 2>/dev/null
}

# Das Syslog-Tag, unter dem die Funktionen unten loggen. healthcheck.sh setzt
# es vor dem Sourcen dieser Datei auf "neanderfunk-healthcheck", damit die
# Zeilen, die es schon immer schrieb, gleich bleiben; alles andere loggt unter
# dem Paketnamen.
: "${HOTFIX_TAG:=neanderfunk-hotfix}"

safety_exit() {
	logger -s -t "$HOTFIX_TAG" "safety checks failed $@, exiting with error code 2"
	exit 2
}

# wahr, solange der Autoupdater laedt oder den Flash schreibt.
#
# Die Marker kommen aus unseren eigenen Hooks in /usr/lib/autoupdater/*.d,
# siehe 20neanderfunk-hotfix dort.
#
# Zusaetzlich der Lock und die Prozessnamen, damit der Schutz auch dann traegt,
# wenn die Hooks einmal nicht greifen: der Autoupdater nimmt
# /var/lock/autoupdater.lock mit flock(LOCK_EX|LOCK_NB) und haelt ihn
# ausdruecklich ueber den sysupgrade hinweg (autoupdater.c: "Unset FD_CLOEXEC
# so the lockfile stays locked during sysupgrade").
#
# Frueher stand hier /tmp/autoupdate.lock. Diese Datei legt heute niemand mehr
# an. Ein Gluon-Mechanismus war sie nie: sie kommt in der gesamten
# Gluon-Historie (5187 Commits, Tags ab v2014.1) und im Paket-Feed (892
# Commits) kein einziges Mal vor. Sie stammt aus eulenfunk/packages e783d3a vom
# 2016-05-06, vier Monate BEVOR Gluon mit 1acb4b1 ueberhaupt einen
# Autoupdater-Lock bekam. Einen Tag nach der Pruefung kam dort auch ein Hook
# dazu, der sie tatsaechlich geschrieben hat (19d53ae,
# upgrade.d/00lockfile) - der ging 2017 beim Zusammenlegen zweier Pakete
# verloren (535b9e3, endgueltig 52685ec), die Pruefungen blieben und wurden in
# diesem Zustand weiterkopiert. Sie ist ersatzlos entfallen; die ganze
# Geschichte steht in docs/autoupdate-lock-nachlese.md.
autoupdater_busy() {
	[ -f /tmp/hotfix.autoupdater-flashing ] && return 0
	[ -f /tmp/hotfix.autoupdater-running ] && return 0
	if command -v flock >/dev/null 2>&1 ; then
		flock -n /var/lock/autoupdater.lock true 2>/dev/null || return 0
	fi
	# nf_running statt pgrep: exakter Namensvergleich ohne die eigene
	# Prozesskette, siehe /lib/gluon/neanderfunk/proc.sh
	nf_running autoupdater && return 0
	nf_running sysupgrade  && return 0
	return 1
}

now_reboot() {
	# erster Parameter: Meldung
	# zweiter, optional: -f erzwingt den Reboot auch bei laufendem Autoupdater
	#
	# Unter hotfix.settings.reboot_uptime_min wird der Befund trotzdem
	# gemeldet, er fuehrt nur nicht zum Reboot - siehe no_action_yet() oben.
	# Der Name des Checks ist das [tag], das der Aufrufer der Meldung voranstellt
	reason_check="${1#*[}" ; reason_check="${reason_check%%]*}"
	if ! uptime_ok && ! acts_immediately "$reason_check" ; then
		no_action_yet "$1"
		return 0
	fi
	logger -s -t "$HOTFIX_TAG" -p 5 "rebooting... reason: $1"
	# Gemeinsames Reboot-Log, siehe /lib/gluon/neanderfunk/reboot.sh: die
	# ersten sechs Reboots je Firmwarestand, ueber alle Pakete zusammen.
	nf_reboot_log "$1"
	# -f setzt sich darueber hinweg, aber nie ueber einen laufenden
	# Flash-Schreibvorgang: Ein unterbrochenes sysupgrade macht aus dem Knoten
	# einen Brick, und das ist kein Check wert.
	if [ -f /tmp/hotfix.autoupdater-flashing ] ; then
		safety_exit "autoupdater is writing the flash"
	fi
	if [ "$2" != "-f" ] && autoupdater_busy ; then
		safety_exit "autoupdate running"
	fi
	# Flash-Sync ohne Haengenbleiben, reboot -f, und sysrq als Nachschlag, falls
	# das Geraet danach noch laeuft. Siehe /lib/gluon/neanderfunk/reboot.sh.
	nf_reboot_hard
}

# --- gemeinsame Sperre fuer WLAN-Eingriffe ----------------------------------
#
# Auf einem Knoten koennen sechs Stellen das WLAN neu starten: ssid-changer
# (jede Minute), ap-timer (jede Minute), linkcheck (alle 5 min),
# healthcheck samt check_hostapd (alle 7), wifi-blackout (alle 10), IfNoWificlient
# (alle 15) und stuendlich ffac-autoupdater-wifi-fallback. Die Einzelinstanz-Locks
# der einzelnen Skripte (fd 200) verhindern nur, dass ein Skript sich selbst
# ueberholt - nicht, dass linkcheck ein "wifi down" absetzt, waehrend
# IfNoWificlient zwischen "wifi down" und "wifi up" steht.
#
# Im Normalbetrieb faellt das nicht auf, weil jede Aktion hinter Arming-Markern
# und Strikes sitzt. Aber eine echte Stoerung trifft alle Checks gleichzeitig,
# und genau dann laufen die Neustarts ineinander - dasselbe Muster, das der
# Grund war, die tecff-Pakete auszubauen.
#
# Die Sperre ist nicht-blockierend: wer sie nicht bekommt, laesst seinen
# Neustart aus und versucht es in der naechsten Runde. Wichtig ist, dass der
# Aufrufer dann seinen Zustand NICHT aufraeumt (keine Strikes loeschen, keinen
# Cooldown-Marker setzen) - sonst faellt die Stoerung unter den Tisch.
#
# Gibt es kein flock, wird wie bisher ohne Sperre gearbeitet: eine fehlende
# Sperre darf einen noetigen Neustart nicht verhindern.
WIFI_LOCK=/var/lock/neanderfunk-wifi.lock

wifi_lock() {
	command -v flock >/dev/null 2>&1 || return 0
	exec 201>>"$WIFI_LOCK" 2>/dev/null || return 0
	flock -n 201 2>/dev/null
}

wifi_unlock() {
	exec 201>&- 2>/dev/null
	return 0
}
