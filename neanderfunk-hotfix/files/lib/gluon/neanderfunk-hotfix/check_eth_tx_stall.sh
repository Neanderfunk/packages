#!/bin/sh
# Einen Knoten rebooten, dessen Ethernet-TX nach einem Transmit-Timeout
# haengt und nicht wiederkommt (mtk_soc_eth auf MT7981/MT7986,
# openwrt/openwrt#17505).
#
# Was der Kernel tut (5.15 mit den Backports 729-19..21):
#   * dev_watchdog() findet eine TX-Queue, die laenger als watchdog_timeo
#     steht (5 s bei mtk_soc_eth), zaehlt
#     /sys/class/net/<dev>/queues/tx-N/tx_timeout hoch und ruft den Treiber.
#     Das wiederholt er alle 5 s, solange die Queue haengt; die WARN-Meldung
#     "NETDEV WATCHDOG ... transmit queue N timed out" kommt nur einmal pro
#     Boot.
#   * mtk_tx_timeout() plant nur dann einen Reset, wenn mtk_hw_reset_check()
#     Fehlerbits im Interrupt-Status der Frame Engine findet. Sonst kehrt es
#     stumm zurueck, und die Queue kann einfach haengen bleiben.
#   * Ein gescheiterter Reset loggt "warm reset failed"; danach sind beide
#     GMACs bis zum Reboot tot, auf manchen Boards angeblich nicht einmal
#     dann wieder da.
#
# Der Trigger ist also: Die tx_timeout-Zaehler eines Netdev steigen weiter
# (der Kernel feuert alle 5 s erneut, solange eine Queue haengt), und
# tx_packets bewegt sich nicht, fuer hotfix.eth_tx_stall.strikes Laeufe in
# Folge (Default 3, ein Lauf pro Minute). "warm reset failed" im dmesg laesst
# einen Lauf doppelt zaehlen und zaehlt auch ohne neue Timeouts (ein toter
# GMAC muss keinen Carrier mehr haben); das beschleunigt einen Reboot, loest
# aber nie allein einen aus.
#
# Die Episode endet ohne Aktion, wenn
#   * TX sich wieder bewegt und keine neuen Timeouts kamen: Der Warm Reset
#     hat geklappt;
#   * keine neuen Timeouts kamen, obwohl TX steht: Der Reset hat geklappt
#     und der Port ist nur still, oder der Carrier ist weg (der
#     Kernel-Watchdog feuert nur mit Carrier, ein gezogenes Kabel startet
#     also auch nie eine Episode).
# Timeouts, waehrend TX sich weiter bewegt (eine Queue haengt, andere
# senden), werden einmal pro Episode geloggt und nie behandelt.
#
# Vor einem Reboot kommt ein Port-Reset: "ethtool -r <dev>" startet
# Autoneg neu, als waere das Kabel gezogen und wieder gesteckt worden
# (14.09.2026). Am Cudy TR3000 mit seinem RTL8221B half nur das;
# ein Reboot mit gestecktem Kabel oft nicht. Wenn die Strikes erreicht sind:
#   1. ethtool -r (wenn ethtool da ist und hotfix.eth_tx_stall.soft_reset
#      nicht 0 ist), auch im Dry Run, es ist harmlos und sagt uns etwas.
#      Nur ins Syslog geloggt, nicht ins Reboot-Log im Flash. Kommt TX
#      zurueck: "recovered after ethtool -r", fertig. Scheitert ethtool
#      (Fixed Link, Treiber ohne nway_reset), direkt weiter zu 2.
#   2. die Strikes werden binnen einer Stunde wieder erreicht: Reboot, im
#      Dry Run "would reboot". Ein ethtool -r pro Port gilt 60 Minuten,
#      ein Port, der nach dem Reset still wird, kann das Eskalieren des
#      Checks also nicht verhindern.
# Ohne ethtool gleich 2., wie bisher; kein "ip link down/up" als Ersatz,
# das kaeme netifd und br-wan in die Quere.
#
# Zweiter, enger Trigger, nur fuer Ports mit RTL8221B-PHY in br-wan (Cudy
# TR3000, WR3000H, M3000): Carrier steht, aber rx_packets bewegt sich nicht
# fuer hotfix.eth_tx_stall.rx_strikes Laeufe (Default 5, also 5 Minuten). Das
# ist der Fall "mit schon gestecktem Kabel gebootet, SerDes-Modus falsch",
# der keinen einzigen TX-Timeout erzeugen muss. Ein Uplink empfaengt alle
# paar Sekunden etwas (ARP, RA, VPN-Keepalives), fuenf Minuten nichts bei
# stehendem Link ist kein Leerlauf.
# Reaktion: nur ethtool -r, nie ein Reboot, hoechstens einmal pro Stunde und
# Port, dasselbe Budget wie Schritt 1 oben, die beiden Trigger setzen einen
# Port also nie zweimal zurueck.
#
# Im Default nur loggen (Dry Run): Die Reaktion ist im Feld unerprobt.
# Damit er rebooten darf:
#     uci set hotfix.eth_tx_stall.dry_run='0' ; uci commit hotfix
# oder fuer die ganze Community in der site.conf:
# hotfix = { eth_tx_stall_dry_run = 0 }.
#
# Nur die Netdevs, die der Treiber selbst registriert (die GMACs,
# eth0/eth1), nicht die DSA-Ports dahinter: /sys/bus/*/drivers/<driver>/*/net/*.
# mtk_soc_eth heisst er auf filogic, MT7621, MT7622 und (OpenWrts eigener
# ramips-Treiber) mt76x8 und mt7620, etwa ein Viertel der Flotte. Weitere
# Treiber:
#     uci add_list hotfix.eth_tx_stall.driver='<name>' ; uci commit hotfix
#
# Testen ohne Reboot (siehe README):
#     HOTFIX_DRYRUN=1 / =0                      Dry Run an / aus fuer einen Lauf
#     HOTFIX_SYSFS=/tmp/fake                    sysfs-Wurzel zum Lesen
#     HOTFIX_DMESG=/tmp/fake.dmesg              Datei statt dmesg
#     HOTFIX_STATE=/tmp/x                       State-Praefix statt /tmp/hotfix.eth_tx_stall
#     HOTFIX_ETHTOOL='echo ethtool'             Befehl statt ethtool

CHECK='eth_tx_stall'
SYSFS="${HOTFIX_SYSFS:-/sys}"
STATE="${HOTFIX_STATE:-/tmp/hotfix.$CHECK}"

# --- ohne Unterprozess entscheiden, ob es hier ueberhaupt etwas zu tun gibt --
#
# Der Eintrag laeuft jede Minute auf JEDEM Knoten, und die allermeisten haben
# kein mtk_soc_eth. Schon das "uci show" aus common.sh waere dort jede Minute
# ein Prozessstart fuer nichts, auf 64-MB-Geraeten aus dem Flash. Deshalb die
# Treiberliste direkt aus /etc/config/hotfix lesen (read ist ein Builtin) und
# common.sh erst laden, wenn ein passendes Netdev da ist. Folge: ein per uci
# ergaenzter Treiber gilt erst nach "uci commit hotfix".
drivers='mtk_soc_eth'
sec=''
if [ -r /etc/config/hotfix ] ; then
	while read -r kw a b _ ; do
		case "$kw" in
			config) sec="$b" ;;
			list)
				case "$sec:$a" in
					"'$CHECK':driver"|"$CHECK:driver")
						b="${b#\'}" ; drivers="$drivers ${b%\'}" ;;
				esac
				;;
		esac
	done < /etc/config/hotfix
fi

devs=''
for drv in $drivers ; do
	for n in "$SYSFS"/bus/*/drivers/"$drv"/*/net/* ; do
		[ -e "$n" ] || continue
		devs="$devs ${n##*/}"
	done
done
[ -n "$devs" ] || exit 0

# Kein Timeout seit dem Boot und keine laufende Episode: fertig, ebenfalls ohne
# Unterprozess. Das ist der Normalfall auf allen ~260 Knoten mit diesem
# Treiber, darunter 64-MB-Geraete (R6120, WR1000) - common.sh und uci erst,
# wenn der Kernel wirklich einen Timeout gezaehlt hat.
# Ports mit RTL8221B-PHY im br-wan, fuer den RX-Ausloeser. Die Treiber sind auf
# jedem filogic-Image registriert; es zaehlt nur, ob der phydev eines Ports auf
# einen davon zeigt. [ -ef ] vergleicht das ohne Prozessstart.
rtl_devs=''
for drvdir in "$SYSFS"/bus/mdio_bus/drivers/*8221B* ; do
	[ -d "$drvdir" ] || continue
	for dev in $devs ; do
		[ "$SYSFS/class/net/$dev/phydev/driver" -ef "$drvdir" ] || continue
		[ -e "$SYSFS/class/net/br-wan/brif/$dev" ] || continue
		case " $rtl_devs " in *" $dev "*) ;; *) rtl_devs="$rtl_devs $dev" ;; esac
	done
done

busy=''
[ -n "$rtl_devs" ] && busy=1
for dev in $devs ; do
	[ -e "$STATE.$dev" ] && busy=1
	for q in "$SYSFS/class/net/$dev"/queues/tx-*/tx_timeout ; do
		[ -r "$q" ] || continue
		v=0
		read -r v < "$q"
		[ "$v" = 0 ] || busy=1
	done
done
[ -n "$busy" ] || exit 0

HOTFIX_TAG='neanderfunk-hotfix'
. /lib/gluon/neanderfunk-hotfix/common.sh

check_disabled "$CHECK" && exit 0
checks_ok || exit 0

if command -v flock >/dev/null 2>&1 ; then
	exec 200<"$0"
	flock -n 200 || exit 0
fi

need=3
nf_uci_get "$NF_UCI_hotfix" "hotfix.$CHECK.strikes"
case "$NF_VAL" in
	''|0|*[!0-9]*) ;;
	*) need="$NF_VAL" ;;
esac

# nur loggen, solange niemand ausdruecklich dry_run=0 gesetzt hat
dry=1
nf_uci_get "$NF_UCI_hotfix" "hotfix.$CHECK.dry_run" && nf_false "$NF_VAL" && dry=''
case "${HOTFIX_DRYRUN:-}" in
	1) dry=1 ;;
	0) dry='' ;;
esac

log() {
	logger -s -t "$HOTFIX_TAG" -p 5 "[$CHECK] $*"
}

# Port-Reset per ethtool -r: an, solange soft_reset nicht 0 ist und ethtool da
ETHTOOL="${HOTFIX_ETHTOOL:-ethtool}"
soft=1
nf_uci_get "$NF_UCI_hotfix" "hotfix.$CHECK.soft_reset" && nf_false "$NF_VAL" && soft=''
command -v "${ETHTOOL%% *}" >/dev/null 2>&1 || soft=''

rx_need=5
nf_uci_get "$NF_UCI_hotfix" "hotfix.$CHECK.rx_strikes"
case "$NF_VAL" in
	''|0|*[!0-9]*) ;;
	*) rx_need="$NF_VAL" ;;
esac

nf_uptime
SOFT_HOLD=3600

# true, wenn der Port-Reset hinter diesem Marker weniger als SOFT_HOLD her ist
soft_recent() {
	local t=''
	[ -r "$1" ] && read -r t < "$1"
	case "$t" in ''|*[!0-9]*) return 1 ;; esac
	[ $((NF_UP - t)) -lt "$SOFT_HOLD" ]
}

# port_reset <dev> <warum>: ethtool -r, Ergebnis ins Syslog; Rueckgabe wie ethtool
port_reset() {
	local out rc
	out="$($ETHTOOL -r "$1" 2>&1)"
	rc=$?
	if [ "$rc" = 0 ] ; then
		log "$1: $2 - port reset (ethtool -r), watching whether it comes back"
		nf_event "[$CHECK]" port
	else
		log "$1: $2 - ethtool -r failed (rc $rc${out:+: $(echo "$out" | head -n 1)})"
	fi
	return "$rc"
}

# dmesg nur lesen, wenn ein Netdev scharf ist und steht - also praktisch nie.
# DMESG_HITS: die letzten zwei passenden Zeilen ohne Zeitstempel, je hoechstens
# 120 Zeichen, zu einer Zeile zusammengezogen
DMESG_READ='' DMESG_FAILED='' DMESG_HITS=''
read_dmesg() {
	[ -n "$DMESG_READ" ] && return
	DMESG_READ=1
	local out line
	if [ -n "$HOTFIX_DMESG" ] ; then
		out="$(grep -e 'NETDEV WATCHDOG' -e 'warm reset' "$HOTFIX_DMESG" 2>/dev/null | tail -n 2)"
	else
		out="$(dmesg 2>/dev/null | grep -e 'NETDEV WATCHDOG' -e 'warm reset' | tail -n 2)"
	fi
	case "$out" in *'warm reset failed'*) DMESG_FAILED=1 ;; esac
	local IFS='
'
	for line in $out ; do
		line="${line#\[*\] }"
		DMESG_HITS="${DMESG_HITS:+$DMESG_HITS | }$(echo "$line" | cut -c1-120)"
	done
}

for dev in $devs ; do
	d="$SYSFS/class/net/$dev"
	st="$STATE.$dev"

	sum=0 inflight=0
	for q in "$d"/queues/tx-* ; do
		[ -r "$q/tx_timeout" ] || continue
		read -r v < "$q/tx_timeout" && sum=$((sum + v))
		if [ -r "$q/byte_queue_limits/inflight" ] ; then
			read -r v < "$q/byte_queue_limits/inflight" && inflight=$((inflight + v))
		fi
	done
	pkts=''
	read -r pkts < "$d/statistics/tx_packets" 2>/dev/null
	[ -n "$pkts" ] || continue
	# carrier ist nicht lesbar (EINVAL), solange das Interface down ist
	carrier=0
	read -r carrier < "$d/carrier" 2>/dev/null

	psum='' ppkts=''
	[ -r "$st" ] && read -r psum ppkts < "$st"
	echo "$sum $pkts" > "$st"
	# Kein Zustand: bisher waren alle Zaehler 0 (sonst gaebe es ihn), also gilt
	# 0 als Vorwert. Ob TX steht, laesst sich erst ab dem naechsten Lauf sagen.
	[ -n "$psum" ] || psum=0
	# counters went backwards (driver reload): start over
	if [ "$sum" -lt "$psum" ] || { [ -n "$ppkts" ] && [ "$pkts" -lt "$ppkts" ] ; } ; then
		rm -f "$st.armed"
		unstrike "$st.s"
		continue
	fi

	rose='' moved=''
	[ "$sum" -gt "$psum" ] && rose=1
	[ -n "$ppkts" ] && [ "$pkts" -gt "$ppkts" ] && moved=1

	# armed = die Timeouts dieser Episode sind geloggt; haelt den Zaehlerstand
	# von vorher
	if [ -n "$rose" ] && [ ! -e "$st.armed" ] ; then
		echo "$psum" > "$st.armed"
		if [ -n "$moved" ] ; then
			log "$dev: tx timeout (count $psum -> $sum), tx still moves, watching"
		else
			log "$dev: tx timeout (count $psum -> $sum), tx_packets at $pkts, watching"
		fi
	fi
	[ -e "$st.armed" ] || continue
	[ -n "$ppkts" ] || continue
	read -r first < "$st.armed"

	if [ -n "$moved" ] ; then
		# TX bewegt sich. Ohne neue Timeouts hat der Warm Reset geklappt; mit
		# neuen haengt eine einzelne Queue, waehrend andere noch senden, das ist
		# nicht der Fall dieses Checks: armed bleiben, aber neu zaehlen.
		if [ -z "$rose" ] ; then
			if [ -e "$st.soft" ] ; then
				log "$dev: tx moves again after tx timeout (count $first -> $sum), recovered after ethtool -r"
				rm -f "$st.soft"
			else
				log "$dev: tx moves again after tx timeout (count $first -> $sum), recovered, no action"
			fi
			rm -f "$st.armed"
		fi
		unstrike "$st.s"
		continue
	fi

	read_dmesg
	if [ -z "$rose" ] && [ -z "$DMESG_FAILED" ] ; then
		# TX steht, aber der Kernel zaehlte keinen neuen Timeout: Der Reset hat
		# geklappt und der Port ist nur still, oder der Carrier ist weg. Beides
		# ist nicht der Haenger.
		log "$dev: no further tx timeouts (count $first -> $sum, carrier $carrier), tx idle or cable out, episode closed, no action"
		rm -f "$st.armed"
		unstrike "$st.s"
		continue
	fi
	n="$(strike "$st.s")"
	[ -n "$DMESG_FAILED" ] && n="$(strike "$st.s")"
	if [ "$n" -lt "$need" ] ; then
		log "$dev: tx_packets stuck at $pkts, tx_timeout $first -> $sum (strike $n of $need${DMESG_FAILED:+, warm reset failed})"
		continue
	fi

	# Stufe 1: Port-Reset, einmal je Stunde und Port. Klappt ethtool nicht,
	# gleich weiter zur Stufe 2.
	if [ -n "$soft" ] && ! soft_recent "$st.soft" ; then
		if port_reset "$dev" "tx hung since tx timeout, tx_packets stuck at $pkts, tx_timeout $first -> $sum" ; then
			echo "$NF_UP" > "$st.soft"
			unstrike "$st.s"
			continue
		fi
	fi

	soft_note=''
	soft_recent "$st.soft" && soft_note=', ethtool -r did not help'
	reason="[$CHECK] $dev: tx hung since tx timeout, tx_packets stuck at $pkts (strike $n of $need), tx_timeout $first -> $sum, bql inflight $inflight, carrier $carrier$soft_note${DMESG_HITS:+; dmesg: $DMESG_HITS}"
	rm -f "$st.armed"
	unstrike "$st.s"
	if [ -n "$dry" ] ; then
		log "dry run, would reboot: ${reason#\[$CHECK\] }"
		continue
	fi
	now_reboot "$reason"
done

# RTL8221B-Uplink: Link da, aber RX steht -> nur Port-Reset, nie Reboot
for dev in $rtl_devs ; do
	d="$SYSFS/class/net/$dev"
	sr="$STATE.$dev.rx"
	rx=''
	read -r rx < "$d/statistics/rx_packets" 2>/dev/null
	[ -n "$rx" ] || continue
	carrier=0
	read -r carrier < "$d/carrier" 2>/dev/null
	prx=''
	[ -r "$sr" ] && read -r prx < "$sr"
	echo "$rx" > "$sr"

	if [ "$carrier" != 1 ] || [ -z "$prx" ] || [ "$rx" != "$prx" ] ; then
		unstrike "$sr.s"
		if [ "$carrier" = 1 ] && [ -n "$prx" ] && [ "$rx" != "$prx" ] && [ -e "$STATE.$dev.soft" ] ; then
			log "$dev: uplink rx moves again after ethtool -r (rx_packets $prx -> $rx), recovered"
			rm -f "$STATE.$dev.soft"
		fi
		continue
	fi

	n="$(strike "$sr.s")"
	[ "$n" = 1 ] && log "$dev: uplink (RTL8221B) has carrier but rx_packets stands at $rx, watching"
	[ "$n" -lt "$rx_need" ] && continue
	unstrike "$sr.s"
	if [ -z "$soft" ] ; then
		log "$dev: uplink rx_packets stuck at $rx with carrier for $n min, no ethtool or soft_reset=0, no action"
		continue
	fi
	soft_recent "$STATE.$dev.soft" && continue
	port_reset "$dev" "uplink (RTL8221B) has carrier but rx_packets stuck at $rx for $n min" &&
		echo "$NF_UP" > "$STATE.$dev.soft"
done
exit 0
