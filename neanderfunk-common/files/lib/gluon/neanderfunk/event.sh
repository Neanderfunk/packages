#!/bin/sh
# Eingriffe der Checks festhalten, damit neanderfunk-respondd sie melden kann
# (statistics.neanderfunk.interventions). Wird von reboot.sh eingebunden:
#
#     nf_event "[check] beliebiger Text" <stufe>
#
# Die Antwort von respondd liest jeder. Deshalb kommt aus dem Text NUR der Name
# in den eckigen Klammern mit, und auch der nur aus a-z, 0-9 und _. Kein
# Freitext, keine MAC, keine IP, keine SSID, kein Interface. Das Modul prueft
# beim Lesen noch einmal dasselbe.
#
# Stufen (feste Liste, auch in respondd.c): reported wifi_restart tunneldigger
# wan port batman station reboot
#
# Im RAM, also seit dem Boot:
#   /tmp/neanderfunk.events         die letzten 10, je Zeile "<uptime> <check>
#                                   <stufe>". Meldungen und geloeschte
#                                   Stationen stehen je Check nur einmal drin,
#                                   sonst verdraengten sie alles andere.
#   /tmp/neanderfunk.wifi_restarts  eine Zeile "<check>:<n> <check>:<n> ..."
# Im Flash, also seit dem letzten Firmware-Update, geschrieben nur bei einem
# Reboot (nf_event_reboot, aufgerufen von nf_reboot_log):
#   /lib/gluon/neanderfunk/reboots  eine Zeile "<check> <uptime> <check>:<n>
#                                   ...": der letzte Reboot, dann die Zaehler
NF_EVENTS=/tmp/neanderfunk.events
NF_WIFI_RESTARTS=/tmp/neanderfunk.wifi_restarts
NF_REBOOTS=/lib/gluon/neanderfunk/reboots

# setzt NF_EV_CHECK. Nur Builtins, auch fuer den Reboot-Pfad ohne fork.
nf_event_check() {
	NF_EV_CHECK=other
	case "$1" in
		'['*']'*) ;;
		*) return ;;
	esac
	set -- "${1#[}"
	set -- "${1%%]*}"
	case "$1" in
		''|*[!a-z0-9_]*) return ;;
	esac
	[ "${#1}" -le 32 ] && NF_EV_CHECK="$1"
}

# zaehlt $NF_EV_CHECK in der Liste "$@" ("name:n" ...) hoch, Ergebnis NF_EV_LIST
nf_event_count() {
	local e n found=''
	NF_EV_LIST=''
	for e ; do
		n="${e#*:}"
		# beschaedigte Datei: "08" waere ein Rechenfehler, und der beendet die
		# Shell, hier also den Reboot
		case "$n" in ''|0*|*[!0-9]*|??????????*) continue ;; esac
		case "$e" in :*|*[!a-z0-9_:]*) continue ;; *:*) ;; *) continue ;; esac
		if [ "${e%%:*}" = "$NF_EV_CHECK" ] ; then
			n=$((n + 1)) ; found=1
		fi
		NF_EV_LIST="$NF_EV_LIST ${e%%:*}:$n"
	done
	[ -n "$found" ] || NF_EV_LIST="$NF_EV_LIST $NF_EV_CHECK:1"
	NF_EV_LIST="${NF_EV_LIST# }"
}

nf_event() {
	local up line='' l n=0 all=''
	nf_event_check "$1"
	if [ "$2" = wifi_restart ] ; then
		[ -f "$NF_WIFI_RESTARTS" ] && read -r line < "$NF_WIFI_RESTARTS"
		# ohne Anfuehrungszeichen: in Worte zerlegen, die Datei schreibt nur
		# diese Funktion
		nf_event_count $line
		echo "$NF_EV_LIST" > "$NF_WIFI_RESTARTS"
	fi
	read -r up l < /proc/uptime
	if [ -f "$NF_EVENTS" ] ; then
		while read -r l ; do
			case "$2 $l" in
				reported\ *\ "$NF_EV_CHECK reported"|station\ *\ "$NF_EV_CHECK station") continue ;;
			esac
			all="$all$l
"
			n=$((n + 1))
		done < "$NF_EVENTS"
	fi
	while [ "$n" -ge 10 ] ; do
		all="${all#*
}"
		n=$((n - 1))
	done
	echo "$all${up%.*} $NF_EV_CHECK $2" > "$NF_EVENTS"
}

# Nur Builtins: Diesen Weg geht auch ein Knoten, der nichts mehr starten kann.
# Hoechstens einmal je Prozess, nf_reboot_log kann beim zweiten Anlauf
# (nf_reboot_nofork) noch einmal kommen. Ab 999 Reboots wird nicht mehr
# geschrieben, damit eine Schleife den Flash nicht ueber Jahre belastet.
nf_event_reboot() {
	local up l line='' sum=0 e
	[ -n "$NF_EV_REBOOT_DONE" ] && return 0
	NF_EV_REBOOT_DONE=1
	nf_event_check "$1"
	[ -f "$NF_REBOOTS" ] && read -r line < "$NF_REBOOTS"
	set -- $line
	[ $# -ge 2 ] && shift 2
	nf_event_count "$@"
	for e in $NF_EV_LIST ; do sum=$((sum + ${e#*:})) ; done
	[ "$sum" -le 999 ] || return 0
	read -r up l < /proc/uptime
	echo "$NF_EV_CHECK ${up%.*} $NF_EV_LIST" > "$NF_REBOOTS"
}
