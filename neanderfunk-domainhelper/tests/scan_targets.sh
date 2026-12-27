#!/bin/sh
# SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
# SPDX-License-Identifier: BSD-3-Clause
#
# Welche Interfaces nimmt dh_scan? Mit nachgebautem "iw", ohne Funk.
# Aufruf: sh tests/scan_targets.sh (aus dem Paketverzeichnis)

LIB="${LIB:-files/lib/gluon/neanderfunk-domainhelper/lib.sh}"
. "$LIB"
T="$(mktemp -d)" || exit 1
trap 'rm -rf "$T"' EXIT
rc=0

sleep() { :; }
# "iw dev" gibt $T/dev aus, "iw dev X scan ..." immer ein BSS
iw() {
	[ $# -eq 1 ] && { cat "$T/dev"; return; }
	echo "BSS 02:00:00:00:00:01(on $2)"
}

# if <name> <typ> [<MHz>]
if_() {
	printf '\tInterface %s\n\t\taddr 02:00:00:00:00:aa\n\t\ttype %s\n' "$1" "$2"
	[ -n "$3" ] && printf '\t\tchannel 1 (%s MHz), width: 20 MHz, center1: %s MHz\n' "$3" "$3"
}

# pruefe <name> <erwartete Interfaces>
pruefe() {
	mkdir -p "$T/w"
	dh_scan "$T/w"
	got="$(cut -d' ' -f1 "$T/w/scan.res" | tr '\n' ' ')"
	if [ "$got" = "$2 " ] ; then echo "ok      $1"
	else echo "FEHLER  $1: erwartet '$2 ', bekommen '$got'" ; rc=1 ; fi
	rm -rf "$T/w"
}

{ echo 'phy#1'; if_ mesh1 'mesh point' 5220; if_ client1 AP 5220
  echo 'phy#0'; if_ mesh0 'mesh point' 2412; if_ client0 AP 2412; } > "$T/dev"
pruefe 'beide Radios mit Mesh' 'mesh0 mesh1'

# FRITZ!Box 4040 mit 5 GHz auf Kanal 140: mesh1 steht vorn und hat keinen Kanal
{ echo 'phy#1'; if_ owe1 AP 5700; if_ client1 AP 5700; if_ mesh1 'mesh point'
  echo 'phy#0'; if_ owe0 AP 2412; if_ client0 AP 2412; if_ mesh0 'mesh point' 2412; } > "$T/dev"
pruefe 'Mesh-Punkt ohne Kanal verdraengt 2.4 GHz nicht' 'mesh0 owe1'

{ echo 'phy#0'; if_ client0 AP; if_ mesh0 'mesh point'; } > "$T/dev"
pruefe 'kein Interface mit Kanal: Mesh-Punkt nehmen' 'mesh0'

{ echo 'phy#0'; if_ client0 AP 2412; } > "$T/dev"
pruefe 'nur ein AP' 'client0'

exit $rc
