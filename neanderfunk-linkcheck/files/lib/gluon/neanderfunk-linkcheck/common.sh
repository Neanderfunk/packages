#!/bin/sh
# nf_running()/nf_count(): Prozesssuche, die sich selbst nie findet.
# Aus neanderfunk-common, siehe dort die Begruendung.
. /lib/gluon/neanderfunk/proc.sh
. /lib/gluon/neanderfunk/reboot.sh
# Gemeinsame Hilfsfunktionen der neanderfunk-linkcheck-Checks. Wird per
# source eingebunden, nicht ausgefuehrt.
#
# Jeder einzelne Check laesst sich auf einem Knoten abschalten:
#     uci set linkcheck.<check>.disabled='1' ; uci commit linkcheck
# Der Name <check> steht im Grund, der vor einem WLAN-Neustart oder Reboot
# geloggt wird, und laesst sich so in `logread -f` ablesen.
# `uci show linkcheck` listet die vorhandenen Namen.
#
# Wie lange nach einem Boot kein Check rebooten darf (Minuten, Default 60):
#     uci set linkcheck.settings.reboot_uptime_min='90' ; uci commit linkcheck
# Fuer die ganze Community vorbelegbar aus der site.conf, siehe
# /lib/gluon/upgrade/500-neanderfunk-linkcheck und die README.
#
# Diese Hilfsfunktionen sind absichtlich aus neanderfunk-hotfix dupliziert
# statt gemeinsam genutzt: Die beiden Pakete sind unabhaengig, keins darf das
# andere installiert brauchen.

# --- Konfiguration einmal je Lauf -------------------------------------------
#
# Jeder uci-Aufruf ist ein eigener Prozess, und auf Geraeten mit 64 MB kommt
# jeder Prozessstart aus dem Flash: der Datei-Cache haelt dort nichts ueber eine
# Minute (Archer C25, 12.09.2026 gemessen - ein Lauf linkcheck.sh startete rund
# 480 Prozesse und brauchte 25 s, das meiste davon uci, grep, cut, touch, rm).
#
# Deshalb holt jedes Skript die Pakete einmal als Text und liest die Werte
# daraus ohne Unterprozess. nf_uci_get legt das Ergebnis in $NF_VAL ab statt es
# auszugeben, weil eine Kommandosubstitution $(...) selbst wieder ein Prozess
# waere. Laufzeit-Deltas (uci set ohne commit) sieht "uci show" genauso wie
# "uci get" - an der Semantik aendert sich nichts.
NF_UCI_linkcheck="$(uci -q show linkcheck 2>/dev/null)"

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

# nf_minutes <option> <vorgabe>: linkcheck.settings.<option> als Minutenzahl in
# NF_VAL, unset oder nicht numerisch ergibt die Vorgabe
nf_minutes() {
	nf_uci_get "$NF_UCI_linkcheck" "linkcheck.settings.$1"
	case "$NF_VAL" in
		''|*[!0-9]*) NF_VAL="$2" ;;
	esac
}

# Sekunden seit dem Boot in NF_UP, ohne sed
nf_uptime() {
	read -r NF_UP _ < /proc/uptime
	NF_UP="${NF_UP%.*}"
}

# uci-Booleans wie get_bool in OpenWrt (/lib/functions.sh) und netifd:
# nf_true/nf_false <wert> akzeptieren 1/true/yes/on/enabled und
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
	nf_uci_get "$NF_UCI_linkcheck" "linkcheck.$1.disabled" && nf_true "$NF_VAL"
}

# wahr, sobald der Knoten alt genug ist, dass ein Check auf seinen Befund
# HANDELN darf: Reboot, WLAN-Neustart, jede Neuinitialisierung des Netzes.
# Unter diesem Limit laeuft ein Check trotzdem und loggt; siehe
# no_action_yet(). Nicht gesetzt oder nicht numerisch ergibt die 60
# Minuten, die hier frueher hardcodiert waren.
uptime_ok() {
	nf_minutes reboot_uptime_min 60
	nf_uptime
	[ "$NF_UP" -gt "$((NF_VAL * 60))" ]
}

# Mindest-Uptime in Sekunden, bevor ein Check ueberhaupt laufen darf
# (Minuten, Default 5):
#     uci set linkcheck.settings.check_uptime_min='10' ; uci commit linkcheck
# Direkt nach einem Boot ist das Netz oft noch nicht oben; ein Anycast-Ping,
# der dann scheitert, ist kein meldenswerter Fehler. Unter diesem Limit
# laeuft gar nichts.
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

# reboot_uptime_limit in Minuten, fuer Log-Meldungen
reboot_uptime_min() {
	nf_minutes reboot_uptime_min 60
	echo "$NF_VAL"
}

# Loggen, dass ein Check etwas gefunden hat, aber noch nicht darauf
# handelt. Zwischen check_uptime_min und reboot_uptime_min laufen die Checks
# und melden, sie rebooten nur nicht und starten kein WLAN neu.
no_action_yet() {
	# $1: der Befund, schon mit seinem [check]-Tag
	logger -s -t "neanderfunk-linkcheck" -p 5 "$1 - no action taken, uptime below linkcheck.settings.reboot_uptime_min ($(reboot_uptime_min)min)"
}

# Aufeinanderfolgende Fehlschlaege zaehlen: strike <praefix> vermerkt einen
# weiteren und gibt aus, wie viele es jetzt sind. Absichtlich eine
# Marker-Datei pro Strike statt einer Zaehler-Datei: Eine Zaehler-Datei wird
# bei jedem Schreiben gekuerzt, ein Kill in diesem Fenster setzt den Zaehler
# also auf null.
strike() {
	local n=1
	while [ -e "$1.$n" ] ; do n=$((n + 1)) ; done
	: > "$1.$n"
	echo "$n"
}

# Nur rm, wenn es ueberhaupt Strikes gibt. Der Normalfall ist "keine", und das
# bei jedem Lauf und jedem Check - ein rm je Aufruf fuer nichts.
unstrike() {
	set -- "$1".*
	[ -e "$1" ] || return 0
	rm -f "$@" 2>/dev/null
}

# wahr, solange der Autoupdater laedt oder flasht.
#
# Beide Skripte dieses Pakets haben sich bisher allein mit /tmp/autoupdate.lock
# geschuetzt - der Datei, die niemand anlegt (kein Gluon-Paket, kein Patch
# unseres Firmware-Trees; auf Knoten mit Wochen Laufzeit existiert sie nicht).
# Der Schutz war damit wirkungslos.
#
# Das ist hier kein Schoenheitsfehler: ffac-autoupdater-wifi-fallback holt einen
# gestrandeten Knoten zurueck, indem es das WLAN herunterfaehrt, sich als Client
# in ein fremdes Freifunk-Netz haengt und darueber eine ganze Firmware laedt.
# Ueber eine solche Strecke dauert das lange, und ein Reboot mittendrin macht
# die Rettung zunichte - beim naechsten Versuch faengt sie wieder von vorn an.
#
# Dieselbe Erkennung wie in neanderfunk-weeklyreboot, bewusst ohne Rueckgriff
# auf Marker eines anderen Pakets: die Sperrdatei, die der Autoupdater
# tatsaechlich haelt, plus die beiden Prozessnamen.
autoupdater_running() {
	if command -v flock >/dev/null 2>&1 ; then
		# exit 0 heisst, der Lock war frei - dann laeuft kein Autoupdater
		flock -n /var/lock/autoupdater.lock true 2>/dev/null || return 0
	fi
	nf_running autoupdater && return 0
	nf_running sysupgrade  && return 0
	return 1
}

# --- gemeinsame Sperre fuer WLAN-Eingriffe ----------------------------------
#
# Auf einem Knoten koennen sechs Stellen das WLAN neu starten: ssid-changer
# (jede Minute), ap-timer (jede Minute), linkcheck (*/5),
# healthcheck samt check_hostapd (*/7), wifi-blackout (*/10), IfNoWificlient
# (*/15) und stuendlich ffac-autoupdater-wifi-fallback. Die Einzelinstanz-Locks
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
# --- Statusmeldungen entrauschen -------------------------------------------
#
# Die Zusammenfassung am Ende von linkcheck.sh ist reiner Zustand und wurde bei
# jedem Lauf (*/5) geschrieben, rund 500 Bytes. Am 2026-09-07 auf einem
# TL-WR1043ND v2 gemessen war neanderfunk-linkcheck damit der groesste
# laufende Posten im Logpuffer: 20956 von 68826 Bytes, also 30%, mehr als
# jeder andere Absender ausser dem einmaligen Kernel-Boot.
#
# Der Puffer ist byte-basiert (system.@system[0].log_size, hier 64 KiB) und
# reicht damit nur gut zwei Stunden zurueck. Jede wiederholte Statuszeile
# verdraengt aeltere Meldungen - also genau das, was man nach einer Stoerung
# sucht.
#
# log_status <schluessel> <signatur> <meldung> schreibt die Meldung nur, wenn
# sich die Signatur seit dem letzten Lauf geaendert hat. Damit ein stabiler
# Knoten nicht voellig verstummt, wird eine unveraenderte Signatur trotzdem
# alle linkcheck.settings.log_heartbeat_min Minuten wiederholt (Vorgabe 60):
#     uci set linkcheck.settings.log_heartbeat_min='30' ; uci commit linkcheck
#
# Ereignismeldungen - verlorene Nachbarn, fehlende Bridges, WLAN-Neustarts,
# Reboots - laufen NICHT hierueber. Die muessen jedes Mal ins Log.
log_heartbeat_limit() {
	nf_minutes log_heartbeat_min 60
	echo $((NF_VAL * 60))
}

log_status() {
	local key="$1" sig="$2" msg="$3"
	local f="/tmp/linkcheck.laststatus.$key"
	local now old_t old_sig

	# Uptime statt date: fork-frei, und /tmp ist nach einem Reboot ohnehin
	# leer, also kann die Zeitbasis nicht ueber einen Neustart hinweg gelten.
	read -r now _ < /proc/uptime
	now="${now%.*}"

	old_t=''
	old_sig=''
	if [ -f "$f" ] ; then
		# IFS= ist hier nicht kosmetisch: die Signatur wird als
		# sigstring=${sigstring}" "... aufgebaut und faengt deshalb mit einem
		# Leerzeichen an. Ein blosses "read -r" schneidet fuehrenden
		# IFS-Whitespace ab, die zurueckgelesene Signatur war also immer um
		# genau ein Byte kuerzer als die aktuelle - am Knoten gemessen 458
		# gegen 459 -, der Vergleich schlug nie an und die Zusammenfassung
		# wurde weiter bei jedem Lauf geschrieben.
		{ IFS= read -r old_t ; IFS= read -r old_sig ; } < "$f"
	fi

	if [ "$sig" = "$old_sig" ] ; then
		case "$old_t" in
			''|*[!0-9]*) old_t=0 ;;
		esac
		nf_minutes log_heartbeat_min 60
		[ $((now - old_t)) -lt $((NF_VAL * 60)) ] && return 0
	fi

	printf '%s\n%s\n' "$now" "$sig" > "$f"
	logger -s -t "neanderfunk-linkcheck" -p 5 "$msg"
}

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
