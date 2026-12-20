#!/bin/sh
# Erreicht dieser Knoten noch den Rest des Netzes?
#
# Zwei unabhaengige Checks, beide erst scharf, wenn der Knoten das
# Ueberwachte seit dem Boot mindestens einmal funktionieren gesehen hat: Ein
# Knoten, der nie ein Gateway hatte, darf deswegen nicht rebooten. Die
# Gateway-Checks eskalieren ueber vier Runs (*/8, also etwa eine halbe
# Stunde), der Anycast-Ping ueber drei Runs mit je 20 Pings, bevor sie
# rebooten, und keiner rebootet in den ersten
# linkcheck.settings.reboot_uptime_min Minuten Uptime.
#
# Das lag als rebootIfNoGw.sh in neanderfunk-hotfix. Es ist eine Frage
# "funktioniert das Netz noch", nicht "ist dieser Knoten gesund", und gehoert
# deshalb hierher zu den anderen Link-Checks. Es bringt seine eigenen Helfer
# mit, statt etwas aus hotfix zu nutzen: Die beiden Pakete bleiben
# voneinander unabhaengig.

. /lib/gluon/neanderfunk-linkcheck/common.sh

autoupdater_running && exit 0

# Einzelinstanz-Lock. Dieses Skript kann laenger laufen als sein Cron-Intervall:
# bis zu zwanzig Pings je Ziel (jedes oeffentliche Prefix, dazu das ULA). Ohne Lock
# startet micrond den naechsten Lauf trotzdem, und zwei gleichzeitige Laeufe
# zaehlen dieselbe Stoerung doppelt in die Strike-Dateien.
#
# Der Deskriptor 200 haelt das Skript selbst offen; busybox' flock kann diese
# Form (am Knoten geprueft). Faellt flock aus, laeuft es wie bisher weiter -
# ein fehlender Lock darf den Check nicht stilllegen.
if command -v flock >/dev/null 2>&1 ; then
	exec 200<"$0"
	if ! flock -n 200 ; then
		exit 0
	fi
fi

# Gar nichts in den ersten linkcheck.settings.check_uptime_min Minuten: Direkt
# nach dem Boot ist die Anycast-Adresse regelmaessig noch nicht erreichbar, und
# das zu melden, wuerde nur unnoetig Alarm machen.
checks_ok || exit 0

reboot_if_old() {
	# $1: check name for the log, $2: reason
	if ! uptime_ok ; then
		no_action_yet "[$1] $2"
		return 0
	fi
	logger -s -t "neanderfunk-linkcheck" -p 5 "[$1] $2, rebooting"
	nf_reboot_log "[$1] $2"
	nf_reboot_hard
	# nf_reboot_hard kehrt nicht unbedingt zurueck, und wenn doch, hat es
	# keinen Sinn, die uebrigen Checks laufen zu lassen: Sie wuerden nur einen
	# zweiten Reboot-Grund fuer dasselbe Ereignis loggen.
	exit
}

# --- batman-Gateway ---------------------------------------------------------
# `batctl gwl -H` listet die Gateways ohne die Kopfzeilen, eine leere Ausgabe
# heisst also: keins in Reichweite. Frueher wurde die Ausgabe von batctl nach
# "No gateways in range" durchsucht, eine Meldung, die das aktuelle batctl gar
# nicht enthaelt; der Check schlug also nie an.
if ! check_disabled no_gateway && [ -z "$(batctl gwl -H 2>/dev/null)" ] ; then
	if [ -f /tmp/linkcheck.gw-seen ] && [ "$(strike /tmp/linkcheck.gw-gone)" -ge 4 ] ; then
		reboot_if_old no_gateway "no batman gateway for 4 checks"
	fi
else
	: > /tmp/linkcheck.gw-seen
	unstrike /tmp/linkcheck.gw-gone
fi

# --- IPv6 anycast -----------------------------------------------------------
#
# Das Prefix kam frueher aus der ERSTEN Adresse, die "ip" auf br-client ausgibt.
# Dort stehen aber mehrere: die oeffentliche aus dem RA, die ULA aus der
# site.conf und die Link-Local-Adresse. Auf vier Knoten gemessen antwortet nur
# das oeffentliche Prefix auf ::ac1 - die ULA nicht, und auf einem Knoten mit
# zwei oeffentlichen Prefixen auch das zweite nicht. Welche Adresse zuerst
# kommt, ist eine Zufaelligkeit der Kernel-Reihenfolge; kippt sie, pingt ein
# bereits scharfer Knoten ins Leere und rebootet nach vier Laeufen.
#
# Also: nur oeffentliche Prefixe (ULA ist fc00::/7, also ^fc/^fd; Link-Local
# faellt schon durch "scope global" weg), und wenn es mehrere gibt, reicht es,
# wenn eines antwortet.
anycast_prefixes() {
	# ein awk statt "awk | sed | grep -v | cut | awk": Adresse ohne Laenge,
	# ULA (fc/fd) weg, die ersten vier Gruppen, jede nur einmal
	ip -6 -o addr show dev br-client scope global 2>/dev/null \
		| awk '{ split($4, a, "/"); p = tolower(a[1]); if (p ~ /^f[cd]/) next;
			split(a[1], g, ":"); x = g[1] ":" g[2] ":" g[3] ":" g[4];
			if (!seen[x]++) print x }'
}

# Dazu als letztes Ziel ::ac1 im ULA-Prefix der Domaene (site.conf prefix6).
# Die Supernodes tragen dort dieselbe Adresse (nodad), sie haengt also nicht
# davon ab, welcher Supernode gerade per RA sein oeffentliches Prefix verteilt:
# Beim Wechsel findet die Neighbor Discovery den naechsten Supernode, das
# oeffentliche Prefix des alten bleibt dagegen bis zum Ende seiner Lifetime
# stehen. Als letztes Ziel, weil noch nicht jeder Supernode die Adresse traegt;
# wo sie fehlt, kostet sie nur dann Zeit, wenn kein oeffentliches ::ac1
# antwortet.
site_ula() {
	lua -e 'local p = require("gluon.site").prefix6(); if p then print(p) end' 2>/dev/null \
		| awk '{ split($1, a, "/"); p = tolower(a[1]); if (p !~ /^f[cd]/) next;
			split(p, g, ":"); print g[1] ":" g[2] ":" g[3] ":" g[4] }'
}

# --- oeffentliches Prefix ueberhaupt vorhanden? ---------------------------
#
# Ansage adorfer: faellt das oeffentliche Prefix weg, nachdem es einmal da war,
# ist das ebenfalls ein Reboot-Grund. Eigener Check, damit im Log steht, welche
# der beiden Bedingungen gegriffen hat - ohne oeffentliches Prefix schlaegt
# naemlich auch der Anycast unten fehl.
#
# Scharf erst, wenn es einmal eines gab: ein Knoten, der noch nie ein RA gesehen
# hat, rebootet dadurch nicht.
# einmal je Lauf, fuer beide Checks unten
prefixes="$(anycast_prefixes)"

if ! check_disabled public_prefix ; then
	if [ -n "$prefixes" ] ; then
		: > /tmp/linkcheck.pubprefix-seen
		unstrike /tmp/linkcheck.pubprefix-gone
	elif [ -f /tmp/linkcheck.pubprefix-seen ] ; then
		logger -s -t "neanderfunk-linkcheck" -p 5 "[public_prefix] no public IPv6 prefix on br-client any more"
		if [ "$(strike /tmp/linkcheck.pubprefix-gone)" -ge 4 ] ; then
			reboot_if_old public_prefix "no public IPv6 prefix for 4 checks"
		fi
	fi
fi

ipv6_subnet=""
returnval=1
for pfx in $prefixes $(site_ula) ; do
	[ -z "$ipv6_subnet" ] && ipv6_subnet="$pfx"   # nur fuer die Logmeldung
	# 20 Pings, eine Antwort genuegt (adorfer 14.10.2026: 3 Strikes statt 4,
	# dafuer 20 statt 10 Pings). Ein Lauf deckt so rund 20 s ab statt 10.
	if ping6 "${pfx}::ac1" -c 20 -w 25 >/dev/null 2>&1 ; then
		ipv6_subnet="$pfx"
		returnval=0
		break
	fi
done

if ! check_disabled ipv6_anycast && { [ "$returnval" -ne 0 ] || [ -z "$ipv6_subnet" ]; } ; then
	if [ -f /tmp/linkcheck.ip6anycast-seen ] ; then
		logger -s -t "neanderfunk-linkcheck" -p 5 "[ipv6_anycast] IPv6 anycast address not reachable"
		if [ "$(strike /tmp/linkcheck.ip6anycast-gone)" -ge 3 ] ; then
			reboot_if_old ipv6_anycast "IPv6 anycast unreachable for 3 checks"
		fi
	fi
else
	: > /tmp/linkcheck.ip6anycast-seen
	unstrike /tmp/linkcheck.ip6anycast-gone
fi

exit 0
