#!/bin/sh
# SPDX-License-Identifier: BSD-3-Clause
#
# Unterbefehl "bridge" von neanderfunk-domainhelper, wird von
# /usr/sbin/neanderfunk-domainhelper gesourct. Alle 91 s aus bridge-loop.sh
# (procd-Dienst, Teil von /etc/init.d/neanderfunk-domainhelper).
#
# Domain-Bruecken erkennen und trennen (docs/entwurf-automesh.md, Fall A).
# Wir fahren mesh.vxlan = false: Steckt am LAN-Mesh ein Knoten einer anderen
# Domain, verschmelzen beide batman-Wolken sofort.
#
# Ablauf:
#   1. LAN-Mesh-Nachbarn (batman-Interfaces ausser mesh-vpn und meshN) per
#      respondd nach ihrer Domain fragen (lib.sh, dh_lan_mesh). Neue
#      Nachbarn sofort, bekannte alle BR_CACHE_AGE Sekunden. Wer antwortet,
#      aber kein batman-Nachbar ist, zaehlt nicht: Den hat schon die
#      Gegenseite getrennt (respondd geht durch die Trennung).
#   2. Ein Nachbar ist fremd nur auf positiven Beleg: Er nennt eine Domain,
#      die in dieser Firmware steht und nicht die eigene ist (_EOL der
#      Sackgasse zaehlt nicht). Unbekannte Codes loesen nichts aus.
#   3. Bruecke gesehen: melden (Syslog, Banner, Statusdatei), bis zum
#      naechsten Lauf warten (BR_FRIST, ein Durchgang der Schleife).
#   4. Dann frisch nachfragen und trennen, wenn ALLES zutrifft:
#      - Trennen nicht abgeschaltet (uci neanderfunk-domainhelper.bridge.cut);
#      - eigenes VPN (batman-Nachbar auf mesh-vpn): Wir behalten unseren
#        Uplink;
#      - die Gegenseite hat einen eigenen Uplink: Der fremde Nachbar erreicht
#        sein Gateway direkt (gateway_nexthop = gateway, nur ueber einen
#        eigenen Tunnel moeglich), oder in batctl gwl steht ein Gateway
#        seiner Domain (Originator 02:ca:ff:ee:<NN>:..). Sonst schnitte das
#        Trennen die Gegenseite vom Netz ab.
#      - Ohne Bridge (swconfig wie Archer C7 oder TL-WR1043ND: alle
#        LAN-Ports sind ein Geraet, der Switch leitet in Hardware weiter,
#        keine Port-Isolation) zusaetzlich: BR_FRIST_SW (2 min) laenger
#        warten, damit eine Gegenseite mit DSA zuerst ihren Port trennen
#        kann, und nur trennen, wenn am LAN kein Nachbar der eigenen Domain
#        haengt. Sonst nur melden (mit Switch-Port aus arl_table, wo der
#        Switch ihn kennt): Trennen kappte nur unsere eigenen Links, die
#        fremden Knoten blieben ueber unseren Switch mit den eigenen
#        verbunden (22.11.).
#      - Mit Bridge (DSA) nur, wenn hinter demselben Port kein Nachbar der
#        eigenen Domain ohne eigenes VPN haengt (ungemanagter Switch am Port,
#        22.12.): Der verloere mit dem Fremden auch uns und damit sein Netz.
#      Getrennt wird nur zur Laufzeit, kein uci commit. Wieder verbunden
#      wird nur, wenn der getrennte Nachbar inzwischen selbst in unserer
#      Domain steht (er ist per follow herueber gewechselt, 22.11.) oder
#      hinter der Trennung ein Nachbar der eigenen Domain ohne eigenes VPN
#      auftaucht (22.12.),
#      sonst bleibt es getrennt bis zum naechsten Neustart: kein erneutes
#      Zusammenwachsen zweier Domains. Faellt danach ein VPN weg und die
#      Wolke steht ohne Gateway da, startet ein Waechter (linkcheck
#      no_gateway) den Knoten neu, dann beginnt die Pruefung von vorn:
#      - Ist der Hardif eine Bridge (br-mesh_other, br-wan bei Mesh-on-WAN,
#        mit DSA je Port ein Geraet): ebtables verwirft batman-Frames
#        (0x4305) an genau dem Port, hinter dem der fremde Nachbar steht
#        (aus der Weiterleitungstabelle der Bridge), fuer uns und fuer die
#        Weiterleitung zu den anderen Ports. Nachbarn der eigenen Domain an
#        anderen Ports bleiben dran. Ist der Port nicht zu finden, die ganze
#        Bridge fuer uns, sofern kein eigener Nachbar ohne VPN daran haengt.
#        Die Nachbarn fallen nach etwa
#        200 s aus batctl n.
#      - Sonst (ein einzelnes Geraet wie eth1.1): "ifdown" nur auf der
#        batman-Schnittstelle (mesh_other_mesh, proto gluon_mesh). Das
#        Geraet und seine link-local-Adresse bleiben, wir koennen den
#        Nachbarn weiter per respondd fragen (der eigene respondd hoert dort
#        dann nicht mehr). Wieder verbunden wird mit "ifup" auf dem
#        gluon_wired-Interface (mesh_other), das die Schnittstelle neu
#        anlegt.
#      Solange getrennt, prueft jeder Lauf, ob die Trennung noch greift
#      (ein Neuladen der Firewall loescht die Regeln), und setzt sie neu;
#      alle BR_LIFT_EVERY Sekunden fragt er den getrennten Nachbarn nach
#      seiner Domain.
#   5. Mehrere Bruecken (0.18): Jeder fremde Nachbar wird fuer sich bewertet,
#      auch wenn an einem anderen Port schon getrennt ist, einer nicht
#      getrennt werden kann oder der getrennte Knoten auf einen anderen Port
#      umgesteckt wird. Wer hinter einem getrennten Port steht, zaehlt nicht
#      noch einmal (er bleibt nach dem Trennen etwa 200 s in batctl n). Ob
#      die Gegenseite einen Uplink hat, gilt bei einer Bridge je Port, denn
#      getrennt wird auch die Weiterleitung zwischen den Ports.
#
# Nur zum Testen: uci set neanderfunk-domainhelper.bridge.test_domain=<d>
# (ohne commit) laesst bridge so tun, als stuende der Knoten in <d>. So
# laesst sich das Trennen gegen Nachbarn der eigenen Domain pruefen, ohne
# eine fremde Domain anzuschliessen.
#
# In einer Domain mit Ortung (neanderfunk_domainhelper.locator.urls, also
# 25_hvb) trennt bridge nicht, sondern startet einmal locate: Das meldet und
# schaltet selbst in die Domain des Nachbarn um.
#
# Ohne eigenes VPN trennt bridge nie; ob ein solcher Knoten selbst die Domain
# wechselt, ist ein eigener Schritt (Entwurf, Abschnitt 0).

BR_DIR=/tmp/neanderfunk-domainhelper.bridge
BR_BANNER=/tmp/neanderfunk-domainhelper.banner
# Ein Durchgang der Schleife (91 s) minus Spiel: erkannt in einem Lauf,
# getrennt im naechsten
BR_FRIST=80
# ohne Bridge (swconfig) 2 min laenger: eine Gegenseite mit DSA trennt zuerst
BR_FRIST_SW=200
BR_CACHE_AGE=900
BR_REEVAL=600
BR_LIFT_EVERY=270

dry=0
case "$1" in
	-n) dry=1 ;;
	'') ;;
	*) echo 'usage: domainhelper bridge [-n]' >&2 ; exit 2 ;;
esac

[ "$(uci -q get gluon-setup-mode.@setup_mode[0].configured)" = 1 ] || exit 0

mkdir -p "$BR_DIR" || exit 1
if [ "$dry" = 0 ] ; then
	if [ -n "$(find "$BR_DIR/lock" -maxdepth 0 -mmin +10 2>/dev/null)" ] ; then
		rmdir "$BR_DIR/lock" 2>/dev/null
	fi
	mkdir "$BR_DIR/lock" 2>/dev/null || exit 0
	trap 'rmdir "$BR_DIR/lock" 2>/dev/null' EXIT
else
	# Trockenlauf ohne Sperre: auf einer Kopie, sonst kaeme er dem Dienst in
	# die Quere
	mkdir -p "$BR_DIR.dry" || exit 1
	for f in seen cuts ; do
		: > "$BR_DIR.dry/$f"
		[ -r "$BR_DIR/$f" ] && cp "$BR_DIR/$f" "$BR_DIR.dry/$f"
	done
	BR_DIR="$BR_DIR.dry"
fi

now="$(dh_uptime)"
own_id="$(dh_own_id)"
own_domain="$(uci -q get gluon.core.domain)"
test_domain="$(uci -q get neanderfunk-domainhelper.bridge.test_domain)"
case "$test_domain" in
	''|*[!A-Za-z0-9_-]*) test_domain= ;;
	*) own_domain="$test_domain" ;;
esac

# Drei Dateien in BR_DIR:
#   seen   offene Bruecken, je fremdem Nachbarn eine Zeile
#          <iface> <nachbar> <domain> <seit> <geprueft> <grund> <eigenes_vpn> <gegenseite_uplink>
#          Grund "neu" = noch nicht bewertet. Die beiden letzten Felder (1/0,
#          vorher -) stehen nach jeder Bewertung, auch wenn der Grund (locate,
#          abgeschaltet) schon vorher feststeht.
#   cuts   Trennungen, je Zeile
#          <ziel> <seit> <domain> <nachbar> <geprueft> <eigenes_vpn> <gegenseite_uplink> <iface>
#   state  eine Zeile fuer respondd (Karte, Statusseite), aus den beiden
#          anderen: die erste offene Bruecke, sonst die juengste Trennung
#          idle | bridge|cut <iface|ziel> <seit> <domain> <nachbar> <geprueft> <grund>
#          [<eigenes_vpn> <gegenseite_uplink>]
SEEN="$BR_DIR/seen"
CUTS="$BR_DIR/cuts"
[ -e "$SEEN" ] || : > "$SEEN"
[ -e "$CUTS" ] || : > "$CUTS"

br_say() {
	if [ "$dry" = 1 ] ; then echo "$*" ; else dh_log "$*" ; fi
}

# Offene Bruecken aus <datei> uebernehmen, state und Banner daraus neu schreiben
# (Banner: Zeilen "<yellow|red>|<text>" fuer nodestatus)
br_publish() {
	local if id dom since ev note vpn peer target st=idle
	[ "$dry" = 1 ] && return 0
	[ "$1" = "$SEEN" ] || mv "$1" "$SEEN"
	: > "$BR_DIR/banner"
	while read -r target since dom id ev vpn peer if ; do
		st="cut $target $since $dom $id $ev getrennt $vpn $peer"
		echo "yellow|Domain-Bruecke zu $dom an $target getrennt (Nachbar $id), bis zum Neustart" >> "$BR_DIR/banner"
	done < "$CUTS"
	local open=
	while read -r if id dom since ev note vpn peer ; do
		[ -n "$open" ] || st="bridge $if $since $dom $id $ev $note"
		[ -n "$open" ] || [ "$vpn" = - ] || st="$st $vpn $peer"
		open=1
		if [ "$note" = neu ] ; then
			echo "yellow|Domain-Bruecke an $if zu $dom (Nachbar $id), wird geprueft" >> "$BR_DIR/banner"
		elif [ "$note" != locate ] ; then
			br_text "$note"
			echo "yellow|Domain-Bruecke an $if zu $dom (Nachbar $id) bleibt: $text" >> "$BR_DIR/banner"
		fi
	done < "$SEEN"
	echo "$st" > "$BR_DIR/state.new" && mv "$BR_DIR/state.new" "$BR_DIR/state"
	if [ -s "$BR_DIR/banner" ] ; then
		mv "$BR_DIR/banner" "$BR_BANNER"
	else
		rm -f "$BR_DIR/banner" "$BR_BANNER"
	fi
}

# Klartext zum Grund, warum nicht getrennt wird
br_text() {
	case "$1" in
		locate) text="Domain mit Ortung, locate schaltet um" ;;
		abgeschaltet) text="Trennen abgeschaltet (uci neanderfunk-domainhelper.bridge.cut)" ;;
		ohne_vpn) text="kein eigenes VPN, Trennen wuerde uns abschneiden" ;;
		gegenseite_ohne_uplink) text="Gegenseite ohne eigenen Uplink, Trennen wuerde sie abschneiden" ;;
		keine_schnittstelle) text="weder Bridge noch gluon_wired-Interface dazu" ;;
		eigene_am_lan) text="am selben Kabel haengt ein Nachbar der eigenen Domain" ;;
		*) text="$1" ;;
	esac
}

br_cut_enabled() {
	case "$(uci -q get neanderfunk-domainhelper.bridge.cut)" in
		0|false|no|off|disabled) return 1 ;;
	esac
	return 0
}

# Fremde Nachbarn aus einer dh_lan_mesh-Datei, je Zeile "<iface> <node_id> <domain> <mac>",
# ohne die hinter einer Trennung (br_behind_cut).
# Nur batman-Nachbarn (mit MAC). Ohne MAC hat die Gegenseite schon getrennt,
# etwa nach unserem Neustart: Dann gibt es keine Bruecke, und ein Trennen
# faende keinen Port und kappte die ganze Bridge samt eigenen Nachbarn (22.12.).
br_foreign() {
	local i id d m
	awk -F "$DH_US" '$2 != "" && $3 != "" && $4 != "" { d = $3; sub(/_EOL$/, "", d); print $1, $2, d, $4 }' "$1" |
	while read -r i id d m ; do
		[ "$d" = "$own_domain" ] && continue
		case "$d" in
			*[!A-Za-z0-9_-]*) continue ;;
		esac
		[ -f "/lib/gluon/domains/$d.json" ] || continue
		# Nachbar in einer Domain mit Ortung (25_hvb): Der schaltet per
		# lan_switch selbst zu uns um; Trennen hielte ihn danach bis zum
		# Neustart ab.
		dh_is_hvb "$d" && continue
		br_behind_cut "$i" "$m" && continue
		echo "$i $id $d $m"
	done
}

# Steht der Nachbar <mac> an <iface> hinter einer bestehenden Trennung? Bei
# Trennung je Port entscheidet sein Port. Ist der nicht zu finden, gilt er als
# dahinter: Sonst wuerde seinetwegen die ganze Bridge getrennt.
br_behind_cut() {
	local target rest port=
	[ -s "$CUTS" ] || return 1
	while read -r target rest ; do
		br_tparts "$target"
		case "$T_KIND" in
			eb) [ "$T_A" = "$1" ] && return 0 ;;
			mif) [ "$T_C" = "$1" ] && return 0 ;;
			ebp)
				[ "$T_A" = "$1" ] || continue
				[ -n "$port" ] || port="$(br_fdb_port "$1" "$2")" || return 0
				[ "$port" = "$T_B" ] && return 0
				;;
		esac
	done < "$CUTS"
	return 1
}

# Alle fremden Nachbarn an <iface> aus einer dh_lan_mesh-Datei, je Zeile eine
# node_id. Mit <port> nur die hinter diesem Port der Bridge.
br_foreign_ids() {
	local i id d m
	awk -F "$DH_US" -v w="$2" '$1 == w && $2 != "" && $3 != "" { d = $3; sub(/_EOL$/, "", d); print $1, $2, d, $4 }' "$1" |
	while read -r i id d m ; do
		[ "$d" = "$own_domain" ] && continue
		case "$d" in
			*[!A-Za-z0-9_-]*) continue ;;
		esac
		[ -f "/lib/gluon/domains/$d.json" ] || continue
		[ -z "$3" ] || [ "$(br_fdb_port "$i" "$m")" = "$3" ] || continue
		echo "$id"
	done
}

# Hat die Gegenseite einen eigenen Uplink? (<iface> <datei> <domain> [<port>])
# Mit <port> (Bridge, getrennt wird nur dieser Port) zaehlt nur, was hinter ihm
# steht: Nach dem Trennen erreichen die Knoten dort die anderen Ports nicht mehr.
# Ohne <port> bleiben sie untereinander verbunden, dann reicht einer am <iface>.
br_far_uplink() {
	local line ids nn nh
	# Ein Gateway ihrer Domain (02:ca:ff:ee:<NN>:..), ueber dieses Kabel
	nn="$(dh_dom_nn "$3")"
	if [ -n "$nn" ] ; then
		for nh in $(batctl gwl -H 2>/dev/null | awk -v n="$nn" -v w="$1" '
				{
					s = tolower($0); sub(/^[ \t]*\*?[ \t]*/, "", s)
					if (substr(s, 1, 14) != "02:ca:ff:ee:" n) next
					if (!match($0, /\[[ \t]*[^] \t]+[ \t]*\]/)) next
					i = substr($0, RSTART + 1, RLENGTH - 2); gsub(/[ \t]/, "", i)
					if (i != w) next
					sub(/^[^)]*\)[ \t]*/, "", s); print substr(s, 1, 17)
				}') ; do
			[ -z "$4" ] || [ "$(br_fdb_port "$1" "$nh")" = "$4" ] || continue
			return 0
		done
	fi
	# Ein fremder Nachbar erreicht sein Gateway direkt, also ueber eigenen Tunnel
	ids="$(br_foreign_ids "$2" "$1" "$4")"
	[ -n "$ids" ] || return 1
	gluon-neighbour-info -i "$1" -d ff02::2:1001 -p 1001 -t 5 \
		-r statistics > "$BR_DIR/stats" 2>/dev/null
	while read -r line ; do
		ST_ID= ; ST_GW= ; ST_NH=
		eval "$(jsonfilter -s "$line" -e 'ST_ID=@.node_id' -e 'ST_GW=@.gateway' \
			-e 'ST_NH=@.gateway_nexthop' 2>/dev/null)"
		ST_ID="$(echo "$ST_ID" | tr 'A-F' 'a-f')"
		echo "$ids" | grep -qxF "$ST_ID" || continue
		[ -n "$ST_GW" ] || continue
		[ "$(echo "$ST_GW" | tr 'A-F' 'a-f')" = "$(echo "$ST_NH" | tr 'A-F' 'a-f')" ] && return 0
	done < "$BR_DIR/stats"
	return 1
}

# Trennen und Freigeben: <ziel> ist eb:<bridge> oder if:<interface>
br_rules() {
	# $1 = -I oder -D, $2 = Bridge
	ebtables-tiny "$1" INPUT -p 0x4305 --logical-in "$2" -j DROP 2>/dev/null
	ebtables-tiny "$1" OUTPUT -p 0x4305 --logical-out "$2" -j DROP 2>/dev/null
}

br_rules_present() {
	ebtables-tiny -L INPUT 2>/dev/null | grep -q -- "-p 0x4305 --logical-in $1 -j DROP" &&
	ebtables-tiny -L OUTPUT 2>/dev/null | grep -q -- "-p 0x4305 --logical-out $1 -j DROP"
}

# Nur ein Port einer Bridge: $1 = -I oder -D, $2 = Port
br_port_rules() {
	ebtables-tiny "$1" INPUT -p 0x4305 -i "$2" -j DROP 2>/dev/null
	ebtables-tiny "$1" OUTPUT -p 0x4305 -o "$2" -j DROP 2>/dev/null
	ebtables-tiny "$1" FORWARD -p 0x4305 -i "$2" -j DROP 2>/dev/null
	ebtables-tiny "$1" FORWARD -p 0x4305 -o "$2" -j DROP 2>/dev/null
}

br_port_rules_present() {
	ebtables-tiny -L INPUT 2>/dev/null | grep -q -- "-p 0x4305 -i $1 -j DROP" &&
	ebtables-tiny -L OUTPUT 2>/dev/null | grep -q -- "-p 0x4305 -o $1 -j DROP" &&
	[ "$(ebtables-tiny -L FORWARD 2>/dev/null | grep -c -E -- "-p 0x4305 -[io] $1 -j DROP")" -ge 2 ]
}

# br_fdb_port <bridge> <mac>: Port der Bridge, hinter dem <mac> steht. Aus
# "brctl showmacs" (busybox, Spalten: port no, mac, is local, ageing), sonst
# aus der Weiterleitungstabelle /sys/class/net/<bridge>/brforward (je
# Eintrag 16 Byte: mac[6], port_no, is_local, ageing[4], port_hi, pad,
# unused[2]) per hexdump; od fehlt in unseren Images.
br_fdb_port() {
	local no p
	dh_is_mac "$2" || return 1
	no="$(brctl showmacs "$1" 2>/dev/null | awk -v m="$2" 'tolower($2) == m && $3 == "no" { print $1 + 0 ; exit }')"
	if [ -z "$no" ] && command -v hexdump >/dev/null 2>&1 ; then
		no="$(hexdump -v -e '16/1 "%02x " "\n"' "/sys/class/net/$1/brforward" 2>/dev/null | awk -v m="$2" '
			function hx(s,   i, v) { v = 0; for (i = 1; i <= length(s); i++) v = v * 16 + index("0123456789abcdef", substr(s, i, 1)) - 1; return v }
			NF >= 16 && ($1 ":" $2 ":" $3 ":" $4 ":" $5 ":" $6) == m && $8 == "00" { print hx($13) * 256 + hx($7) ; exit }')"
	fi
	[ -n "$no" ] || return 1
	for p in "/sys/class/net/$1/brif/"* ; do
		[ -r "$p/port_no" ] || continue
		[ "$(( $(cat "$p/port_no") ))" = "$no" ] && { echo "${p##*/}" ; return 0 ; }
	done
	return 1
}

# br_own_behind <bridge> <port|-> <datei>: Haengt hinter diesem Port (- = an
# der ganzen Bridge) ein Nachbar der eigenen Domain ohne eigenes VPN? <datei>
# hat Zeilen "<node_id> <mac>" der eigenen Nachbarn. Wer auf statistics nicht
# antwortet, gilt als ohne VPN: im Zweifel nicht trennen. Gibt seine node_id aus.
br_own_behind() {
	local id mac line vpn
	[ -s "$3" ] || return 1
	gluon-neighbour-info -i "$1" -d ff02::2:1001 -p 1001 -t 5 \
		-r statistics > "$BR_DIR/ownst" 2>/dev/null
	while read -r id mac ; do
		[ "$2" = - ] || [ "$(br_fdb_port "$1" "$mac")" = "$2" ] || continue
		vpn=0
		while read -r line ; do
			dh_stat_vpn "$line" "$id" && vpn=1
		done < "$BR_DIR/ownst"
		[ "$vpn" = 0 ] && { echo "$id" ; return 0 ; }
	done < "$3"
	return 1
}

# br_arl_port <mac>: Switch-Port aus arl_table (swconfig, nur manche Switches)
br_arl_port() {
	local sw
	command -v swconfig >/dev/null 2>&1 || return 1
	sw="$(swconfig list 2>/dev/null | awk '/^Found:/ { print $2 ; exit }')"
	[ -n "$sw" ] || return 1
	swconfig dev "$sw" get arl_table 2>/dev/null | awk -v m="$1" '
		tolower($0) ~ m { sub(/:.*/, ""); print ; exit }' | grep .
}

br_iface_up() {
	[ "$(ubus call "network.interface.$1" status 2>/dev/null | jsonfilter -e '@.up' 2>/dev/null)" = true ]
}

# Ziele: eb:<bridge> (ganze Bridge fuer uns), ebp:<bridge>:<port> (ein
# Port), mif:<batman-interface>:<gluon_wired-interface>:<geraet>
br_tparts() {
	local IFS=:
	set -- $1
	T_KIND="$1" T_A="$2" T_B="$3" T_C="$4"
}

br_do_cut() {
	br_tparts "$1"
	case "$T_KIND" in
		eb) br_rules_present "$T_A" || br_rules -I "$T_A" ;;
		ebp) br_port_rules_present "$T_B" || br_port_rules -I "$T_B" ;;
		mif) ifdown "$T_A" ;;
		if) ifdown "$T_A" ;;
	esac
}

br_do_lift() {
	br_tparts "$1"
	case "$T_KIND" in
		eb) br_rules -D "$T_A" ;;
		ebp) br_port_rules -D "$T_B" ;;
		mif) ifup "$T_B" ;;
		if) ifup "$T_A" ;;
	esac
}

# Greift die Trennung noch?
br_still_cut() {
	br_tparts "$1"
	case "$T_KIND" in
		eb) br_rules_present "$T_A" ;;
		ebp) br_port_rules_present "$T_B" ;;
		mif|if) ! br_iface_up "$T_A" ;;
	esac
}

# Geraet, ueber das der getrennte Nachbar per respondd zu fragen ist
br_query_dev() {
	br_tparts "$1"
	case "$T_KIND" in
		eb|ebp) echo "$T_A" ;;
		mif) echo "$T_C" ;;
	esac
}

# Domain eines Nachbarn per respondd an <geraet>: br_peer_domain <geraet> <node_id>
br_peer_domain() {
	local line
	dh_respondd "$1" nodeinfo "$BR_DIR/peer"
	while read -r line ; do
		NI_ID= ; NI_DC= ; NI_SC=
		eval "$(jsonfilter -s "$line" -e 'NI_ID=@.node_id' \
			-e 'NI_DC=@.system.domain_code' -e 'NI_SC=@.system.site_code' 2>/dev/null)"
		[ "$(echo "$NI_ID" | tr 'A-F' 'a-f')" = "$2" ] || continue
		dh_domain_of "$NI_DC" "$NI_SC"
		return 0
	done < "$BR_DIR/peer"
	return 1
}

# br_own_list <nodeinfo-datei>: eigene Nachbarn aus respondd-Antworten, je
# Mesh-MAC eine Zeile "<node_id> <mac>" (fuer br_own_behind)
br_own_list() {
	local line mac
	while read -r line ; do
		NI_ID= ; NI_DC= ; NI_SC=
		eval "$(jsonfilter -s "$line" -e 'NI_ID=@.node_id' \
			-e 'NI_DC=@.system.domain_code' -e 'NI_SC=@.system.site_code' 2>/dev/null)"
		NI_ID="$(echo "$NI_ID" | tr 'A-F' 'a-f')"
		dh_is_nodeid "$NI_ID" && [ "$NI_ID" != "$own_id" ] || continue
		[ "$(dh_domain_of "$NI_DC" "$NI_SC")" = "$own_domain" ] || continue
		for mac in $(jsonfilter -s "$line" -e '@.network.mesh[*].interfaces[*][*]' \
				2>/dev/null | tr 'A-F' 'a-f') ; do
			dh_is_mac "$mac" && echo "$NI_ID $mac"
		done
	done < "$1"
}

# Ziel zum batman-Hardif <device> und Nachbarn <mac>: ebp:<device>:<port>
# bei einer Bridge mit bekanntem Port, eb:<device> bei einer Bridge sonst,
# mif:<batman-interface>:<gluon_wired-Interface>:<device> ohne Bridge,
# sonst nichts
br_target() {
	local m p port
	if [ -d "/sys/class/net/$1/bridge" ] ; then
		if port="$(br_fdb_port "$1" "$2")" ; then
			echo "ebp:$1:$port"
		else
			echo "eb:$1"
		fi
		return 0
	fi
	m="$(ubus call network.interface dump 2>/dev/null | jsonfilter \
		-e "@.interface[@.l3_device='$1' && @.proto='gluon_mesh'].interface" 2>/dev/null | head -n 1)"
	case "$m" in
		*_mesh) p="${m%_mesh}" ;;
		*) return 0 ;;
	esac
	[ "$(ubus call "network.interface.$p" status 2>/dev/null | jsonfilter -e '@.proto' 2>/dev/null)" = gluon_wired ] || return 0
	echo "mif:$m:$p:$1"
}

# --- Trennungen bis zum Neustart halten ---------------------------------------

# br_hold: eine Zeile aus cuts pruefen (h_*). Rueckgabe 1 = aufgehoben
br_hold() {
	local qd pd own
	if [ "$dry" = 1 ] || [ $((now - h_eval)) -ge "$BR_LIFT_EVERY" ] ; then
		# Ist der getrennte Nachbar inzwischen in unserer Domain (follow)?
		qd="$(br_query_dev "$h_target")"
		pd=
		[ -n "$qd" ] && pd="$(br_peer_domain "$qd" "$h_node")"
		if [ "$dry" = 1 ] ; then
			echo "getrennt: $h_target seit $((now - h_since)) s, Nachbar $h_node jetzt in ${pd:-?}"
			return 0
		fi
		if [ -n "$pd" ] && [ "$pd" = "$own_domain" ] ; then
			br_do_lift "$h_target"
			br_say "Domain-Bruecke: Nachbar $h_node ist jetzt in $own_domain, Trennung $h_target aufgehoben"
			return 1
		fi
		# Ist hinter der Trennung ein eigener Nachbar ohne VPN aufgetaucht?
		# (br_peer_domain hat $BR_DIR/peer eben gefuellt)
		br_tparts "$h_target"
		case "$T_KIND" in
			eb|ebp)
				br_own_list "$BR_DIR/peer" > "$BR_DIR/own"
				if own="$(br_own_behind "$T_A" "${T_B:--}" "$BR_DIR/own")" ; then
					br_do_lift "$h_target"
					br_say "Domain-Bruecke: Nachbar $own aus $own_domain ohne eigenes VPN haengt hinter der Trennung $h_target, aufgehoben"
					return 1
				fi
				;;
		esac
		h_eval="$now"
	fi
	if [ "$dry" = 0 ] && ! br_still_cut "$h_target" ; then
		br_say "Domain-Bruecke: Trennung $h_target war aufgehoben, setze sie neu"
		br_do_cut "$h_target"
	fi
	return 0
}

if [ -s "$CUTS" ] ; then
	: > "$CUTS.new"
	while read -r h_target h_since h_dom h_node h_eval h_vpn h_peer h_if <&3 ; do
		if br_hold ; then
			echo "$h_target $h_since $h_dom $h_node $h_eval $h_vpn $h_peer $h_if" >> "$CUTS.new"
		else
			# Domains der Nachbarn gleich neu erfragen
			rm -f "$BR_DIR/cache.ts"
		fi
	done 3< "$CUTS"
	if [ "$dry" = 1 ] ; then
		rm -f "$CUTS.new"
	else
		mv "$CUTS.new" "$CUTS"
	fi
fi

# --- LAN-Mesh-Nachbarn ----------------------------------------------------------

# br_gone [<grund>]: keine offene Bruecke (mehr)
br_gone() {
	[ -s "$SEEN" ] && br_say "Domain-Bruecke weg${1:+ ($1)}"
	[ "$dry" = 1 ] || : > "$SEEN"
	br_publish "$SEEN"
}

batctl n -H 2>/dev/null | awk '
	$1 != "mesh-vpn" && $1 !~ /^mesh[0-9]+$/ && $2 ~ /^[0-9a-fA-F][0-9a-fA-F]:/ { print $1, tolower($2) }' |
	sort -u > "$BR_DIR/macs"
if [ ! -s "$BR_DIR/macs" ] ; then
	[ "$dry" = 1 ] && echo 'keine LAN-Mesh-Nachbarn'
	br_gone 'keine LAN-Mesh-Nachbarn'
	exit 0
fi

# Domains der Nachbarn: neu fragen, wenn ein Nachbar unbekannt oder die
# letzte Abfrage zu alt ist
cache="$BR_DIR/cache"
need=0
cts=-1
[ -r "$BR_DIR/cache.ts" ] && read -r cts < "$BR_DIR/cache.ts"
if [ "$dry" = 1 ] || [ ! -r "$cache" ] || [ "$cts" -lt 0 ] || [ $((now - cts)) -ge "$BR_CACHE_AGE" ] ; then
	need=1
else
	awk -F "$DH_US" '$4 != "" { print $1, $4 }' "$cache" | sort -u > "$BR_DIR/known"
	[ -z "$(grep -vxFf "$BR_DIR/known" "$BR_DIR/macs")" ] || need=1
fi
br_refresh() {
	dh_lan_mesh "$own_id" "$cache.new" && mv "$cache.new" "$cache"
	[ "$dry" = 1 ] || echo "$(dh_uptime)" > "$BR_DIR/cache.ts"
}
if [ "$need" = 1 ] ; then
	br_refresh
fi
if [ "$dry" = 1 ] ; then
	echo 'LAN-Mesh-Nachbarn (iface node_id domain mac):'
	tr "$DH_US" ' ' < "$cache" | sed 's/^/  /'
fi

br_foreign "$cache" > "$BR_DIR/foreign"
if [ ! -s "$BR_DIR/foreign" ] ; then
	[ "$dry" = 1 ] && echo "keine offene Domain-Bruecke (eigene Domain $own_domain)"
	br_gone
	exit 0
fi

# --- Bruecken gesehen -----------------------------------------------------------

# Liste der offenen Bruecken nachfuehren: neue melden, verschwundene streichen.
# due=1, wenn die Frist einer neuen um ist oder eine nach BR_REEVAL s neu zu
# bewerten ist.
due="$dry"
: > "$SEEN.new"
done_ids=' '
while read -r f_if f_id f_dom f_mac ; do
	case "$done_ids" in *" $f_if/$f_id "*) continue ;; esac
	done_ids="$done_ids$f_if/$f_id "
	line="$(grep "^$f_if $f_id $f_dom " "$SEEN")"
	if [ -z "$line" ] ; then
		br_say "Domain-Bruecke an $f_if: Nachbar $f_id ist in $f_dom, eigene Domain $own_domain${test_domain:+ (Test)}"
		line="$f_if $f_id $f_dom $now 0 neu - -"
	fi
	echo "$line" >> "$SEEN.new"
	set -- $line
	[ $((now - $4)) -ge "$BR_FRIST" ] || continue
	[ "$6" = neu ] || [ $((now - $5)) -ge "$BR_REEVAL" ] || continue
	due=1
done < "$BR_DIR/foreign"
while read -r line ; do
	set -- $line
	case "$done_ids" in *" $1/$2 "*) ;; *) br_say "Domain-Bruecke an $1: Nachbar $2 aus $3 ist weg" ;; esac
done < "$SEEN"
if [ "$due" = 0 ] ; then
	br_publish "$SEEN.new"
	exit 0
fi

# --- Entscheiden ----------------------------------------------------------------

# br_judge <iface> <node_id> <domain> <mac> <seit>: setzt note (leer = trennen),
# text, target, peer_up. Rueckgabe 1: noch warten.
br_judge() {
	local port own
	note= text= target="$(br_target "$1" "$4")"
	br_tparts "$target"
	# Fuer die Karte immer beide Seiten bewerten: eigenes VPN (own_vpn), Uplink
	# der Gegenseite, auch wenn der Grund unten schon vorher feststeht
	peer_up=0
	br_far_uplink "$1" "$cache" "$3" "$([ "$T_KIND" = ebp ] && echo "$T_B")" && peer_up=1
	if [ -n "$hvb" ] ; then
		note=locate
	elif [ "$cut_on" = 0 ] ; then
		note=abgeschaltet
	elif [ "$own_vpn" = 0 ] ; then
		note=ohne_vpn
	elif [ "$peer_up" = 0 ] ; then
		note=gegenseite_ohne_uplink
	elif [ -z "$target" ] ; then
		note=keine_schnittstelle
	fi
	br_text "$note"
	[ -z "$note" ] || return 0
	case "$target" in
		mif:*)
			# Ohne Bridge (swconfig): keine Port-Isolation
			[ "$dry" = 1 ] || [ $((now - $5)) -ge "$BR_FRIST_SW" ] || return 1
			if awk -F "$DH_US" -v w="$1" -v o="$own_domain" '$1 == w && $3 == o { f = 1 } END { exit !f }' "$cache" ; then
				note=eigene_am_lan
				port="$(br_arl_port "$4")"
				text="ohne Port-Isolation, am selben LAN auch Nachbarn der eigenen Domain${port:+ (fremder Nachbar an Switch-$port)}"
			fi
			;;
		eb:*|ebp:*)
			# Eigene Nachbarn ohne VPN hinter demselben Port (Switch
			# dazwischen): Trennen naehme ihnen das Netz, und follow
			# schoebe sie dann zwischen den Domains hin und her (22.12.)
			awk -F "$DH_US" -v w="$1" -v o="$own_domain" \
				'$1 == w && $2 != "" && $3 == o && $4 != "" { print $2, $4 }' "$cache" > "$BR_DIR/own"
			if own="$(br_own_behind "$T_A" "${T_B:--}" "$BR_DIR/own")" ; then
				note=eigene_am_lan
				text="Nachbar $own der eigenen Domain ohne VPN haengt am selben Kabel${T_B:+ ($T_B)}"
			fi
			;;
	esac
	return 0
}

own_vpn=0
dh_has_vpn && own_vpn=1
cut_on=0
br_cut_enabled && cut_on=1
hvb="$(nf_site_get '@.neanderfunk_domainhelper.locator.urls[0]')"
[ "$dry" = 1 ] && echo "eigenes VPN: $own_vpn"

# Frisch nachfragen, bevor getrennt wird
if [ "$dry" = 0 ] && [ -z "$hvb" ] && [ "$cut_on$own_vpn" = 11 ] ; then
	br_refresh
	br_foreign "$cache" > "$BR_DIR/foreign"
	if [ ! -s "$BR_DIR/foreign" ] ; then
		mv "$SEEN.new" "$SEEN"
		br_gone 'bei der Nachfrage nicht mehr fremd'
		exit 0
	fi
fi

: > "$SEEN.next"
while read -r f_if f_id f_dom f_since f_eval f_note f_vpn f_peer <&3 ; do
	f_mac="$(awk -v i="$f_if" -v n="$f_id" -v d="$f_dom" '$1 == i && $2 == n && $3 == d { print $4 ; exit }' "$BR_DIR/foreign")"
	# bei der Nachfrage weg oder eben mit einem anderen Nachbarn getrennt
	[ -n "$f_mac" ] || continue
	br_behind_cut "$f_if" "$f_mac" && continue
	if [ "$dry" = 0 ] ; then
		if [ $((now - f_since)) -lt "$BR_FRIST" ] ||
				{ [ "$f_note" != neu ] && [ $((now - f_eval)) -lt "$BR_REEVAL" ] ; } ; then
			echo "$f_if $f_id $f_dom $f_since $f_eval $f_note $f_vpn $f_peer" >> "$SEEN.next"
			continue
		fi
	fi
	if ! br_judge "$f_if" "$f_id" "$f_dom" "$f_mac" "$f_since" ; then
		echo "$f_if $f_id $f_dom $f_since $f_eval $f_note $f_vpn $f_peer" >> "$SEEN.next"
		continue
	fi
	[ "$dry" = 1 ] && echo "Nachbar $f_id in $f_dom an $f_if: Gegenseite mit Uplink: $peer_up"

	if [ -n "$note" ] ; then
		if [ "$f_note" != "$note" ] ; then
			br_say "Domain-Bruecke an $f_if zu $f_dom (Nachbar $f_id) bleibt: $text"
			if [ "$note" = locate ] && [ "$dry" = 0 ] ; then
				printf '#!/bin/sh\nexec /usr/sbin/neanderfunk-domainhelper locate\n' > "$BR_DIR/locate.run"
				chmod +x "$BR_DIR/locate.run"
				start-stop-daemon -S -b -x "$BR_DIR/locate.run"
			fi
		fi
		echo "$f_if $f_id $f_dom $f_since $now $note $own_vpn $peer_up" >> "$SEEN.next"
		continue
	fi

	# --- Trennen ---
	if [ "$dry" = 1 ] ; then
		echo "wuerde trennen: $target ($f_if), Nachbar $f_id in $f_dom, bis zum Neustart"
		continue
	fi
	br_do_cut "$target"
	echo "$target $now $f_dom $f_id $now $own_vpn $peer_up $f_if" >> "$CUTS"
	br_say "Domain-Bruecke getrennt: $target ($f_if), Nachbar $f_id in $f_dom, eigene Domain $own_domain${test_domain:+ (Test)}, bis zum Neustart"
done 3< "$SEEN.new"
rm -f "$SEEN.new"
if [ "$dry" = 1 ] ; then
	rm -f "$SEEN.next"
else
	br_publish "$SEEN.next"
fi
exit 0
