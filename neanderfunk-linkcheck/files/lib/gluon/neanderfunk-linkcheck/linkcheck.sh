#! /bin/sh
# Link- und Topologie-Checks: Hat dieser Knoten noch die Nachbarn,
# batman-Interfaces und Bridge-Ports, die er vorher hatte? uci-Schluessel
# siehe common.sh.

. /lib/gluon/neanderfunk-linkcheck/common.sh

valuecheck ()
# prueft mehrere Probleme am selben Interface, versucht sie zu beheben und rebootet als letztes Mittel
{
  logstring=${logstring}" "${linkname}"."${check}":"${wert}
  # Signatur fuer log_status: nur "hat welche" gegen "hat keine". Die Rohzahlen
  # in logstring schwanken bei jedem Lauf - Scan-Ergebnisse und
  # Originator-Zaehler gehen staendig um ein paar hoch und runter -, als
  # Vergleichsgrundlage waeren sie also wertlos. Fuer die Frage, ob sich am
  # Zustand etwas geaendert hat, zaehlt allein die Null.
  if [ "${wert}" -ge 1 ] 2>/dev/null ; then
    sigstring=${sigstring}" "${linkname}"."${check}":+"
  else
    sigstring=${sigstring}" "${linkname}"."${check}":0"
  fi
  pb="/tmp/linkcheck.${linkname}.${check}"

  if [ ! -f "${pb}.inhood" ] ; then
    # erst scharf, wenn in dieser Laufzeit eine echte Nachbarschaft (>=2) gesehen wurde
    [ "${wert}" -gt "1" ] && : > "${pb}.inhood"
    return
  fi

  if [ "${wert}" -ge "1" ] ; then
    # Links sind zurueck, Strikes vergessen
    unstrike "${pb}.linkpb"
    return
  fi

  # scharf und jetzt auf null: eskalieren. Frueher war das eine verschachtelte
  # if/elif-Kaskade, die auch in die Stufen darunter durchfiel; der 3.
  # Fehlschlag loggte dadurch zusaetzlich den 2. und schrieb dessen Marker neu.
  case "$(strike "${pb}.linkpb")" in
    1)
      logger -s -t "neanderfunk-linkcheck" -p 5 "[${checkgroup}] lost neighbours 1st: ${linkname}.${check}"
      ;;
    2)
      logger -s -t "neanderfunk-linkcheck" -p 5 "[${checkgroup}] lost neighbours 2nd: ${linkname}.${check}"
      ;;
    3)
      # Einmal je Run, nicht einmal je Check. Ein echter Ausfall reisst alle
      # Checks gleichzeitig mit, sie erreichen also alle im selben Run ihren
      # 3. Strike. Frueher hiess das ein vollstaendiger WLAN-Restart plus
      # sleep 15 je Interface, und jedes neue "wifi down" fuhr in das vorige
      # "wifi up", bevor es sich gesetzt hatte. Minutenlanges Hin und Her, und
      # der Restart bekam nie eine faire Chance. Die Strikes zaehlen weiter je
      # Check, die Eskalation zum 4. (Reboot) ist also unveraendert.
      if ! uptime_ok ; then
        no_action_yet "[${checkgroup}] lost neighbours 3rd: ${linkname}.${check}"
      elif [ -n "${wifi_restarted}" ] ; then
        logger -s -t "neanderfunk-linkcheck" -p 5 "[${checkgroup}] lost neighbours 3rd: ${linkname}.${check}, wifi already restarted this run"
      elif ! wifi_lock ; then
        # gemeinsame Sperre, siehe common.sh. wifi_restarted bleibt ungesetzt:
        # der Neustart ist nicht passiert, also darf ihn der naechste Lauf
        # nachholen.
        logger -s -t "neanderfunk-linkcheck" -p 5 "[${checkgroup}] lost neighbours 3rd: ${linkname}.${check}, but another check is already restarting wifi"
      else
        logger -s -t "neanderfunk-linkcheck" -p 5 "[${checkgroup}] lost neighbours 3rd: ${linkname}.${check}, wifi restart"
        wifi_restarted=1
        wifi down
        killall hostapd >/dev/null 2>&1
        rm -f /var/run/wifi-*.pid >/dev/null 2>&1
        # Kein "wifi config" zwischen down und up: das erkennt unter OpenWrt 23.05
        # neue Radios und macht dabei "uci commit wireless" - samt offener
        # Laufzeit-Aenderungen (Offline-SSID, ap-timer). Fuer den Neustart unnoetig.
        wifi up
        wifi_unlock
        sleep 15
      fi
      ;;
    *)
      # nicht in den ersten linkcheck.settings.reboot_uptime_min Minuten
      # Uptime. Das Scharfschalten ueber .inhood begrenzt einen Ausfall schon
      # auf einen Reboot (die Marker liegen in /tmp), das hier senkt die Rate
      # zusaetzlich. Erst melden, dann entscheiden: so steht der Befund in
      # jedem Fall im Log.
      if ! uptime_ok ; then
        no_action_yet "[${checkgroup}] lost neighbours 4th: ${linkname}.${check}"
        return
      fi
      logger -s -t "neanderfunk-linkcheck" -p 5 "[${checkgroup}] lost neighbours 4th: ${linkname}.${check}, rebooting!"
      # Der Grund muss den Reboot ueberleben - der Ringpuffer tut es nicht.
      nf_reboot_log "[${checkgroup}] lost neighbours 4th: ${linkname}.${check}"
      sleep 10
      autoupdater_running && exit
      nf_reboot_hard
      # nf_reboot_hard kehrt nicht unbedingt zurueck
      exit
      ;;
  esac
}
## script start

# nicht laufen, waehrend der Knoten Firmware laedt oder flasht
autoupdater_running && exit 0

# Einzelinstanz-Lock. Dieses Skript kann laenger laufen als sein Cron-Intervall:
# je Radio zwei "sleep 4" um den Scan, bis zu 20 s fuer ein haengendes iw
# (nf_iw), 15 Sekunden nach einem WLAN-Neustart, 10 vor einem Reboot. Ohne Lock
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

# Zwei Thresholds, bewusst getrennt:
#   unter linkcheck.settings.check_uptime_min (Vorgabe 5 min) laeuft gar
#     nichts - das Netz kommt noch hoch, und "keine Nachbarn" oder "Anycast
#     antwortet nicht" ist dann kein Fehler, der eine Meldung wert ist;
#   unter linkcheck.settings.reboot_uptime_min (Vorgabe 60 min) laufen die
#     Checks und melden, was sie finden, aber nichts startet WLAN neu oder
#     rebootet.
checks_ok || exit 0

# nf_iw <ausgabedatei> <iw-argumente...>: iw mit Zeitgrenze. Rueckgabe: die von
# iw, 125 wenn es haengt. An einem verklemmten Radio kann iw im Kernel
# feststecken (D-Zustand); dann wirkt auch kill -9 nicht. Deshalb:
# - Es laeuft im Hintergrund, nach 20 s geht es ohne Ergebnis weiter.
# - Es erbt den Lock (fd 200) nicht. Sonst hielte das haengende iw ihn fuer
#   immer, und linkcheck liefe bis zum Reboot nie wieder.
# - Steckt noch eines aus einem frueheren Lauf fest, startet kein neues, sonst
#   kaeme alle 5 Minuten eines dazu.
iwhang=/tmp/linkcheck.iwhang
nf_iw() {
  local out="$1" p='' n=0
  shift
  if [ -e "$iwhang" ] ; then
    read -r p < "$iwhang"
    if [ "$(cat "/proc/$p/comm" 2>/dev/null)" = iw ] ; then
      return 125
    fi
    logger -s -t "neanderfunk-linkcheck" -p 5 "iw (pid $p) does not hang anymore"
    rm -f "$iwhang"
  fi
  ( exec iw "$@" > "$out" 2>/dev/null 200>&- ) &
  p=$!
  while [ $n -lt 20 ] && kill -0 $p 2>/dev/null ; do sleep 1 ; n=$((n + 1)) ; done
  if kill -0 $p 2>/dev/null ; then
    kill -9 $p 2>/dev/null
    echo $p > "$iwhang"
    logger -s -t "neanderfunk-linkcheck" -p 5 "iw $* hangs, skipped"
    return 125
  fi
  wait $p
}

ifnameseparator=','  # charcters like . - # or even : may cause issues

# Einmal je Lauf statt je Abschnitt und Interface, siehe nf_uci_get in common.sh.
NF_UCI_wireless="$(uci -q show wireless 2>/dev/null)"
batn="$(batctl n 2>/dev/null)"
batif="$(batctl if 2>/dev/null)"

# batman-Interfaces aus "batctl if" ("mesh0: active"), ohne cut
batmeshs=''
while IFS= read -r l ; do
  [ -n "$l" ] && batmeshs="$batmeshs ${l%%:*}"
done <<EOF
$batif
EOF

# Verschiedene Nachbar-MACs je Interface aus "batctl n", ein awk fuer alle
# Interfaces. Frueher je Interface "batctl n|tail|grep|awk|sort|uniq|wc",
# sieben Prozesse. Die zwei Kopfzeilen fallen weg (NR>2). Der Vergleich ist
# jetzt exakt: "grep eth0" traf frueher auch "eth0.1".
batncounts=" $(printf '%s\n' "$batn" | awk 'NR>2 && !s[$1" "$2]++ {c[$1]++} END {for (i in c) printf "%s=%d ", i, c[i]}')"

# Wert <name> aus einer "name=n name=n"-Liste in NF_VAL, 0 wenn nicht drin
list_count() {
  case "$1" in
    *" $2="*) NF_VAL="${1#*" $2="}" ; NF_VAL="${NF_VAL%% *}" ;;
    *) NF_VAL=0 ;;
  esac
}


# 1) ueber die vorhandenen batman-Interfaces nach direkten Nachbarn suchen
checkgroup='batadv_neighbours'
if ! check_disabled "$checkgroup" ; then
linkname='batadv'
# (Hier stand eine Weiche fuer batctl-Versionen vor 2016.3, die "batctl -n"
# statt "batctl n" brauchten. Gluon 2023.2 bringt batman-adv 2023.1 mit.)
for batm in ${batmeshs}; do
  list_count "$batncounts" "$batm"
  check=${batm}
  wert=$NF_VAL
  valuecheck ${check}
done
fi

# 2) ueber die WLAN-Mesh-Interfaces nach anderen SSIDs auf demselben WLAN suchen, per iw scan lowpri

# Der Scan bricht Mesh-Links auf wifi6-Hardware (mt7915). Auf den aelteren
# mt76-Chips nicht: ein Xiaomi 4A Gigabit (ramips/mt7621, mt7603e plus
# mt76x2e) scannt ohne Probleme.
#
# Frueher wurde dazu das OpenWrt-Target auf "mediatek" geprueft, und das ging
# gar nicht: Ein D-Link COVR-X1860, genau das Geraet, fuer das der Schutz
# geschrieben wurde, ist ein mt7621-SoC mit mt7915-Radios und meldet
# DISTRIB_TARGET='ramips/mt7621'. Der Test traf also nie, und der Knoten wurde
# trotzdem gescannt. Jetzt wird je Radio der Treiber gefragt; der Test auf das
# Target bleibt nur als Fallback, wenn der Treiber-Link nicht lesbar ist
# (Interface down, kein sysfs-Eintrag).
. /etc/openwrt_release 2>/dev/null
gluontarget="${DISTRIB_TARGET%%/*}"
# Ist dieses Netdev wirklich up? Das uci-Flag "disabled" reicht nicht: Auf
# einem COVR-X1860 hat mesh_radio1 disabled='0' und ein Netdev, aber
# operstate "down", weil radio1 auf Kanal "auto" steht und ein
# Mesh-Interface einen festen braucht. Ein Scan oder eine Abfrage auf so einem
# Interface liefert immer null, und ein Radio, das vor dem Abschalten scharf
# war, wuerde bis zum Reboot eskalieren, nur weil es jemand abgeschaltet hat.
# Ein Radio, das nur taub ist, ist im Betrieb weiter up; das hier verdeckt
# also nicht den Fall, fuer den es diese Checks gibt.
iface_is_up() {
  # $1: ifname
  local st
  [ -r "/sys/class/net/$1/operstate" ] || return 1
  read -r st < "/sys/class/net/$1/operstate"
  [ "$st" = "up" ]
}

radio_is_wifi6() {
  # $1: ifname; 0 ja, 1 nein, 2 iw haengt
  #
  # Die Frage, um die es hier eigentlich geht, ist nicht "ist das ein mt7915",
  # sondern "zerlegt ein Scan auf diesem Radio seine Mesh-Links". Das haengt an
  # der Faehigkeit des Radios, nicht am Treibernamen. Die Faehigkeit meldet der
  # Treiber selbst: "iw phy <phy> info" fuehrt bei Wi-Fi 6 "HE Iftypes", bei
  # Wi-Fi 7 zusaetzlich "EHT Iftypes". Die Zuordnung Interface -> phy kommt
  # aus dem sysfs: /sys/class/net/<if>/phy80211/name.
  #
  # Vorher stand hier /etc/board.json (.wlan.<phy>.info.bands.*.he). Unter
  # Gluon 2025.1 fehlt dort der wlan-Abschnitt aber genau bei den Radios am
  # PCIe (COVR X1860 mit mt7915, 28.09.2026): board.json entsteht offenbar,
  # bevor diese Treiber geladen sind. Nur Radios im SoC (1043v2, ath9k) standen
  # drin. iw fragt den laufenden Treiber und kennt jedes Radio.
  local phy info
  phy="$(cat "/sys/class/net/$1/phy80211/name" 2>/dev/null)"
  if [ -n "$phy" ] ; then
    nf_iw /tmp/linkcheck.iwphy phy "$phy" info
    [ $? -eq 125 ] && return 2
    info="$(cat /tmp/linkcheck.iwphy 2>/dev/null)"
    rm -f /tmp/linkcheck.iwphy
    if [ -n "$info" ] ; then
      case "$info" in
        *"HE Iftypes"*|*"EHT Iftypes"*) return 0 ;;
      esac
      # iw kennt den phy und meldet kein HE -> belastbares Nein
      return 1
    fi
  fi

  # Rueckfall, falls iw nichts liefert (kein phy im sysfs, iw fehlt).
  # Erst nach dem Kernelmodul fragen, nicht nach dem Treibernamen: auf einem
  # ZyXEL NWA50AX Pro (mediatek/filogic) sitzen die Radios im SoC und der
  # Treiber heisst "mt798x-wmac", das Modul ist aber dasselbe mt7915e wie auf
  # der COVR. Der Treibername allein verfehlt jeden filogic-Knoten.
  mod="$(readlink -f "/sys/class/net/$1/device/driver/module" 2>/dev/null)"
  [ -n "$mod" ] || mod="$(readlink -f "/sys/class/net/$1/device/driver" 2>/dev/null)"
  case "${mod##*/}" in
    mt7915*|mt798*) return 0 ;;
  esac
  [ "$gluontarget" = "mediatek" ]
}
checkgroup='bsses'
if ! check_disabled "$checkgroup" ; then
  checks=''
  linksexist=''
  # Hier stand eine feste Liste von neun Sektionsnamen fuer radio0 bis radio2.
  # owe_radio* kam darin ueberhaupt nicht vor - OWE-Interfaces wurden also nie
  # geprueft, seit es sie gibt.
  #
  # Jetzt aus uci: was konfiguriert ist, weiss uci, nicht wir. Die Praefixe sind
  # bewusst aufgezaehlt statt "alles mit ifname" - wan_radio* (privates WLAN)
  # gehoert nicht in diese Pruefung. Nebenbei traegt das auch Geraete mit mehr
  # als drei Radios, die es ab Gluon 2025.1 geben kann.
  set -f ; oldifs="$IFS" ; IFS='
'
  for l in $NF_UCI_wireless ; do
    case "$l" in
      wireless.client_radio[0-9]*.ifname=*|wireless.owe_radio[0-9]*.ifname=*|wireless.mesh_radio[0-9]*.ifname=*|wireless.batmesh_radio[0-9]*.ifname=*|wireless.ibss_radio[0-9]*.ifname=*)
        l="${l#wireless.}"
        linksexist="$linksexist wireless.${l%%.*}"
        ;;
    esac
  done
  IFS="$oldifs" ; set +f
  # alte scans wegraeumen (rm nur, wenn es welche gibt)
  set -- /tmp/linkcheck.iwscan.*
  [ -e "$1" ] && rm -f "$@"
  for linkexist in $linksexist; do
    nf_uci_get "$NF_UCI_wireless" "$linkexist.ifname" || continue
    linkname="$NF_VAL"
    if ! iface_is_up "${linkname}" ; then
      continue
     fi
    # einmal erkannt gilt bis zum Reboot, spart iw
    [ -e "/tmp/linkcheck.wifi6.${linkname}" ] && continue
    radio_is_wifi6 "${linkname}"
    rc=$?
    # iw haengt: nicht scannen, das haengte genauso
    [ $rc -eq 2 ] && continue
    if [ $rc -eq 0 ] ; then
      # Einmal je Boot, nicht alle fuenf Minuten. Auf einem ZyXEL NWA50AX Pro
      # feuert das bei jedem Run fuer mesh0, client0 und client1 - drei gleiche
      # Zeilen alle fuenf Minuten, rund 1700 am Tag, die dasselbe sagen wie die
      # erste. Der State ist statisch: Ein Radio hoert nicht auf, wifi6 zu sein.
      if [ ! -e "/tmp/linkcheck.wifi6.${linkname}" ] ; then
        touch "/tmp/linkcheck.wifi6.${linkname}"
        logger -s -t "neanderfunk-linkcheck" -p 5 "[bsses] ${linkname} is wifi6/mt7915, not scanning it (logged once per boot)"
      fi
      continue
     fi
    nf_uci_get "$NF_UCI_wireless" "$linkexist.device"
    iwfile=/tmp/linkcheck.iwscan.$NF_VAL
    if [ ! -f $iwfile ] ; then
      sleep 4
      nf_iw "$iwfile" dev "${linkname}" scan lowpri passive
      if [ $? -eq 125 ] ; then
        rm -f "$iwfile"
        continue
       fi
      sleep 4
     fi
    bsses=$(grep -c "BSS .*:.*:.*:.*:.*:.*(on.*)" "$iwfile")
    checks="bsses"
##   nach BSSIDs mit dem Namen des WLAN-Mesh suchen
#    unset bssid
#    bssid=$(uci get $linkexist.mesh_id 2>/dev/null)
#    if [ -z "$bssid" ] ; then
#      bssid=$(uci get $linkexist.ssid)
#     fi
#    wifimeshneighbors=$(cat $iwfile|grep $bssid|wc -l)
#    checks="wifimeshneighbors bsses"
    # ${checks}, nicht ${check}s: Letzteres haengte ein woertliches "s" an
    # das, was $check aus dem vorigen Abschnitt noch enthielt (etwa
    # "primary0s"). $wert blieb also leer, und dieser ganze BSS-Check tat
    # still nichts, waehrend der teure Teil oben (zwei sleeps plus ein iw scan
    # je Radio) weiter alle 5 Minuten lief. Ausserdem wuchs $check dadurch mit
    # jeder Iteration um ein "s".
    for check in ${checks}; do
      eval "wert=\$${check}"
      valuecheck ${check}
     done
   done
 fi

# 3) auf verschwindende batman-Interfaces pruefen
  # (hier stand frueher eine Begleitliste "wirebatlinks", gesetzt und nie gelesen)
  # Ausnahmeliste, keine Pruefliste: was hier drinsteht, wird vom
  # Originator-Check weiter unten NICHT als Reboot-Bedingung gewertet. Ein
  # fehlender Eintrag heisst also nicht "wird uebersehen", sondern "wird
  # mitgeprueft und kann bis zum Reboot eskalieren". Fest standen hier mesh0 bis
  # mesh3, was heute reicht, aber eben nur zufaellig.
  wifibatlinks=''
  set -f ; oldifs="$IFS" ; IFS='
'
  for l in $NF_UCI_wireless ; do
    case "$l" in
      wireless.mesh_radio[0-9]*.ifname=*|wireless.ibss_radio[0-9]*.ifname=*|wireless.batmesh_radio[0-9]*.ifname=*)
        l="${l#*=}" ; l="${l#\'}"
        wifibatlinks="$wifibatlinks ${l%\'}"
        ;;
    esac
  done
  IFS="$oldifs" ; set +f
  # Liefert uci nichts - kein wireless-Config, kaputtes uci -, dann lieber die
  # alte feste Liste als eine leere: eine leere Ausnahmeliste wuerde die
  # WLAN-Mesh-Interfaces in die Reboot-Bedingung hineinnehmen.
  case "$wifibatlinks" in
    *[!\ ]*) ;;
    *) wifibatlinks='mesh0 mesh1 mesh2 mesh3' ;;
  esac

  # Bestand der batman-Interfaces aus allen moeglichen Quellen, wohl unnoetig
  # aus "batctl if" und den Interfaces mit Nachbarn in "batctl n" (beides
  # oben einmal geholt), ohne sort|uniq
  batinterfaces=' '
  for b in ${batmeshs} ${batncounts} ; do
    b="${b%%=*}"
    case "$batinterfaces" in
      *" $b "*) ;;
      *) batinterfaces="$batinterfaces$b " ;;
    esac
  done
#  echo batinterfaces $batinterfaces

  # Flag-Dateien in /tmp anlegen
  for batinterface in ${batinterfaces}; do
: > /tmp/linkcheck.batinterface${ifnameseparator}${batinterface}${ifnameseparator}up
   done
  # alle frueher gesehenen Interfaces aus den Flag-Dateien holen
  for batupfiles in "/tmp/linkcheck.batinterface${ifnameseparator}*${ifnameseparator}up"; do
    :
   done
  # pruefen, ob alle frueher gesehenen in der aktuellen Liste sind
  checkgroup='batinterfaces'
  for batups in ${batupfiles}; do
    check_disabled "$checkgroup" && break
    [ -e "${batups}" ] || continue
    batifupf="${batups#*${ifnameseparator}}" ; batifupf="${batifupf%%${ifnameseparator}*}"
    # case statt [[ =~ ]]: busybox-ash 1.30 (OpenWrt 19.07) kennt =~ nicht
    case "$batinterfaces" in *"${batifupf}"*) found=1 ;; *) found='' ;; esac
    if [ -n "$found" ]; then
      wert='2'
     else
      wert='0'
      logger -s -t "neanderfunk-linkcheck" -p 5 batman interface ${batifupf} gone missing
     fi
    linkname='batinterfaces'
    check=${batifupf}
    valuecheck ${check}
   done

  # pruefen, ob alle frueher gesehenen batman-Interfaces da sind (inhood-Datei) und ob sie spaeter verschwanden
  batmanoriginatorsfile="/tmp/linkcheck.batmanoriginators.list"
  batctl o|tail -n +3>${batmanoriginatorsfile}
  checkgroup='batman_originators'
  for batups in ${batupfiles}; do
    check_disabled "$checkgroup" && break
    [ -e "${batups}" ] || continue
    # an ${ifnameseparator} schneiden, Feld 2, wie in der Schleife oben. Das
    # schnitt noch an ".", aus der Zeit, als der Separator ein Punkt war
    # (geaendert in 4942b30). Mit dem Komma als Separator gibt es gar kein
    # drittes Punkt-Feld: batifupf blieb leer, [[ ! "$x" =~ "" ]] ist falsch,
    # weil eine leere Regex auf alles passt, und dieser ganze Originator-Check
    # lief nie.
    batifupf="${batups#*${ifnameseparator}}" ; batifupf="${batifupf%%${ifnameseparator}*}"
    case "$wifibatlinks" in *"${batifupf}"*) wifilink=1 ;; *) wifilink='' ;; esac
    if [ -z "$wifilink" ]; then    # do not check for wifimesh links as check/reboot condition!
#      echo check if by file: ${batifupf} # individually previsously seen file
      bators=$(grep -c -- "${batifupf}" "${batmanoriginatorsfile}")
      # Hier stand eine eigene Zeile "on bat if <if> : <n> originators", bei
      # jedem Lauf und je Interface. Sie ist ersatzlos entfallen: dieselbe Zahl
      # landet zwei Zeilen weiter ueber valuecheck als
      # "batman.originators.<if>:<n>" in der Zusammenfassung. Zwei Zeilen je
      # Lauf fuer nichts, in einem Puffer, der nur gut zwei Stunden zurueck
      # reicht.
      wert=${bators}
      linkname='batman.originators'
      check=${batifupf}
      valuecheck ${check}
     fi
   done

## 4) Bridges und ihre Ports
#
# Gelesen aus /sys/class/net/<bridge>/brif. Das ist exakt; die
# Leerzeichen-Spalten von brctl zu parsen (cut -c 100-), haengt von der
# Breite des Bridge-Namens und der ID ab und liefert still nichts, wenn die
# abweichen.
#
# Die Port-Haelfte davon gab es frueher ein zweites Mal in
# neanderfunk-hotfix. Sie liegt jetzt hier: Ein Port, der aus seiner Bridge
# faellt, ist eine Link-Frage, und zwei unabhaengige Kopien haetten denselben
# Ausfall doppelt eskaliert.
if ! check_disabled bridges || ! check_disabled bridge_ports ; then
  bridges_now=""
  for brif in /sys/class/net/*/brif ; do
    [ -d "$brif" ] || continue
    b="${brif%/brif}" ; b="${b##*/}"
    bridges_now="$bridges_now $b"
    : > "/tmp/linkcheck.bridge-seen.$b"
    for port in "$brif"/* ; do
      [ -e "$port" ] || continue
      : > "/tmp/linkcheck.brport-seen.$b.${port##*/}"
    done
  done

  if ! check_disabled bridges ; then
    checkgroup='bridges'
    linkname='bridge'
    for f in /tmp/linkcheck.bridge-seen.* ; do
      [ -e "$f" ] || continue
      b="${f#/tmp/linkcheck.bridge-seen.}"
      case " $bridges_now " in
        *" $b "*) wert=2 ;;
        *) wert=0 ; logger -s -t "neanderfunk-linkcheck" -p 5 "[bridges] bridge $b gone missing" ;;
      esac
      check="$b"
      valuecheck "$check"
    done
  fi

  if ! check_disabled bridge_ports ; then
    checkgroup='bridge_ports'
    linkname='bridgeport'
    for f in /tmp/linkcheck.brport-seen.* ; do
      [ -e "$f" ] || continue
      rest="${f#/tmp/linkcheck.brport-seen.}"
      b="${rest%%.*}"
      port="${rest#*.}"
      if [ -e "/sys/class/net/$b/brif/$port" ] ; then
        wert=2
      else
        wert=0
        logger -s -t "neanderfunk-linkcheck" -p 5 "[bridge_ports] $port dropped out of bridge $b"
      fi
      # ifnameseparator, nicht ":" - siehe seine Definition oben; die Datei
      # warnt selbst, dass ":" in diesen Marker-Dateinamen Probleme machen kann
      check="${b}${ifnameseparator}${port}"
      valuecheck "$check"
    done
  fi
fi

## 5) WLAN-Mesh-Nachbarn je Mesh-Interface
#
# Aus neanderfunk-hotfix hierher verschoben: "Hat dieses Radio alle Nachbarn
# verloren" ist eine Link-Frage. valuecheck setzt genau die gewuenschte Regel
# schon um: scharf ab >=2 gesehenen, dann eskalieren, wenn es auf null faellt.

# Mesh-Radios aus der wireless-Config, fuer die Abschnitte 5 und 6
mesh_radios=' '
set -f ; oldifs="$IFS" ; IFS='
'
for l in $NF_UCI_wireless ; do
  case "$l" in
    wireless.mesh_radio[0-9]*|wireless.ibss_radio[0-9]*)
      l="${l#wireless.}" ; l="${l%%[.=]*}"
      case "$mesh_radios" in *" $l "*) ;; *) mesh_radios="$mesh_radios$l " ;; esac
      ;;
  esac
done
IFS="$oldifs" ; set +f

# $1 mesh_radio-Sektion -> dev (Interface), 1 wenn abgeschaltet oder nicht oben
mesh_radio_dev() {
  nf_uci_get "$NF_UCI_wireless" "wireless.$1.device" ; radio="$NF_VAL"
  nf_uci_get "$NF_UCI_wireless" "wireless.${radio}.disabled" && nf_true "$NF_VAL" && return 1
  nf_uci_get "$NF_UCI_wireless" "wireless.$1.disabled" && nf_true "$NF_VAL" && return 1
  nf_uci_get "$NF_UCI_wireless" "wireless.$1.ifname" || return 1
  dev="$NF_VAL"
  iface_is_up "$dev"
}

# $1 dev, $2 Zieldatei; 1 wenn iw haengt (nf_iw)
mesh_station_dump() {
  nf_iw "$2" dev "$1" station dump
  [ $? -ne 125 ]
}

# Bei 802.11s nur Peers mit zustande gekommener Verbindung (mesh plink
# ESTAB). "station dump" fuehrt auch Anklopfer (OPN_RCVD, LISTEN, von
# Knoten auf Nachbarkanaelen oder mit abgelaufenem Peering); gezaehlt
# machten sie den Check scharf, ohne dass je ein Mesh bestand, und ihr
# Verschwinden fuehrte bis zum Reboot. Belegt am 27.09.2026: 1122
# geloggte Zustaende mit >=5 "Peers" bei 0 batman-Nachbarn, 5 unnoetige
# Reboots in einer Testinstallation. IBSS kennt keinen Plink-Zustand, dort
# zaehlt weiter jede Station. Gibt die Peer-MACs aus.
mesh_peers() { # $1 mesh_radio, $2 dump
  case "$1" in
    mesh_radio*) awk '/^Station /{m=$2} /mesh plink:[ \t]*ESTAB/{print m}' "$2" ;;
    *)           awk '/^Station /{print $2}' "$2" ;;
  esac
}

dumped=' '
checkgroup='mesh_neighbours'
if ! check_disabled "$checkgroup" ; then
  linkname='meshpeers'
  for mesh_radio in $mesh_radios ; do
    mesh_radio_dev "$mesh_radio" || continue
    dump="/tmp/linkcheck.meshpeers.${mesh_radio}.dump"
    mesh_station_dump "$dev" "$dump" || continue
    dumped="$dumped$mesh_radio "
    wert=$(mesh_peers "$mesh_radio" "$dump" | wc -l)
    check="${mesh_radio}"
    valuecheck "$check"
  done
fi

## 6) Unicast ueber jedes WLAN-Mesh-Radio
#
# Belegt am 29.09.2026 am MERCUSYS MR90X (MT7986, Gluon 2023.2): nach einem
# WLAN-Scan (iw scan lowpri wie iwinfo scan, nur auf einem Radio) kam auf
# BEIDEN Radios kein Unicast mehr durch. Broadcast und Multicast liefen
# weiter: batman-OGMs in beide Richtungen, beim Nachbarn TQ 254, alle Plinks
# ESTAB, die eigene Sendestatistik meldete Erfolg. Kein Check oben sieht das,
# und batman haelt den WLAN-Weg fuer gut und nimmt nicht einmal ein laufendes
# VPN. Ein Knoten nur mit WLAN-Mesh ist dann weg, bis gateway.sh nach 4x8
# Minuten rebootet (in der ersten Stunde gar nicht). "wifi down; wifi up"
# behebt es.
#
# Probe: je Mesh-Radio bis zu drei Peers aus Abschnitt 5 per ping6 an ihre
# Link-Local-Adresse (EUI-64 aus der Peer-MAC, so vergeben Gluon-Knoten sie
# auf den Mesh-Interfaces), direkt auf dem Mesh-Interface, ohne batman. Eine
# Antwort genuegt. Ohne Peer gibt es nichts zu pruefen, das ist Sache von
# mesh_neighbours. Scharf erst nach der ersten Antwort, so dass Peers, die
# grundsaetzlich nicht antworten, nie eskalieren.
ll_of_mac() { # aa:bb:cc:dd:ee:ff -> fe80::a8bb:ccff:fedd:eeff
  oldifs="$IFS" ; IFS=:
  set -- $1
  IFS="$oldifs"
  [ $# -eq 6 ] || return 1
  printf 'fe80::%x%s:%sff:fe%s:%s%s\n' $(( 0x$1 ^ 2 )) "$2" "$3" "$4" "$5" "$6"
}

checkgroup='mesh_unicast'
if ! check_disabled "$checkgroup" ; then
  linkname='meshunicast'
  for mesh_radio in $mesh_radios ; do
    mesh_radio_dev "$mesh_radio" || continue
    dump="/tmp/linkcheck.meshpeers.${mesh_radio}.dump"
    case "$dumped" in
      *" $mesh_radio "*) ;;
      *) mesh_station_dump "$dev" "$dump" || continue ;;
    esac
    tried=0 ; wert=0
    for mac in $(mesh_peers "$mesh_radio" "$dump" | head -n 3) ; do
      ll=$(ll_of_mac "$mac") || continue
      tried=$((tried + 1))
      if ping6 -c 2 -W 1 -w 3 -I "$dev" "$ll" >/dev/null 2>&1 ; then
        wert=2
        break
      fi
    done
    [ "$tried" -gt 0 ] || continue
    [ "$wert" -eq 0 ] && logger -s -t "neanderfunk-linkcheck" -p 5 "[mesh_unicast] $dev: $tried mesh peers established, none answers unicast"
    check="${mesh_radio}"
    valuecheck "$check"
  done
fi

## 7) einzelne Mesh-Peers, die keinen Unicast mehr annehmen
#
# Belegt am 25.11.2026 im 21_dias-Labor (MR80X v2, M60): Startet ein Knoten
# neu, behaelt sein Nachbar oft den alten Stationseintrag (Plink bleibt
# ESTAB) samt der alten Block-Ack-Sitzung. Der neu gestartete Knoten zaehlt
# seine Sequenznummern ab 0, der Nachbar verwirft dessen Unicast als "alt",
# bis die Nummern das alte Fenster ueberholt haben (bis zu 2047 Rahmen, bei
# wenig Verkehr Stunden). OGMs und Multicast laufen ohne Block-Ack weiter,
# batman sieht den Nachbarn also. mesh_unicast (Abschnitt 6) merkt davon
# nichts, solange einer von drei Peers antwortet, und auf dem neu
# gestarteten Knoten fuehrt es zum naechsten Neustart, der beim Nachbarn
# die naechste veraltete Sitzung erzeugt. Kernel-Fix: mac80211 "mesh: tear
# down BA sessions when the peer link goes down" (Florian Maurer).
#
# Hier je Peer: Jeder Peer im Zustand ESTAB bekommt zwei Pings an seine
# Link-Local-Adresse (parallel). Scharf ist ein Peer, wenn er in dieser
# Laufzeit schon einmal geantwortet hat oder batman ihn auf dem Interface
# als Nachbarn fuehrt (dann ist es ein Gluon-Knoten, und der antwortet).
# Bleibt ein scharfer Peer zwei Laeufe hintereinander stumm, wird nur sein
# Stationseintrag geloescht: "iw dev <mesh> station del <mac>". Der Link
# steht in Sekunden neu, mit frischen Sitzungen. Hoechstens einmal je Peer
# in 30 min und hoechstens drei je Lauf. Antwortet auf einem Radio kein
# einziger Peer, bleibt es bei Abschnitt 6 (wifi restart, reboot).
checkgroup='mesh_peer_unicast'
if ! check_disabled "$checkgroup" && [ -z "${wifi_restarted}" ] ; then
  pdir=/tmp/linkcheck.peer
  mkdir -p "$pdir"
  nf_uptime ; now="$NF_UP"
  dels=0
  for mesh_radio in $mesh_radios ; do
    # nur 802.11s: IBSS kennt keinen Plink
    case "$mesh_radio" in mesh_radio*) ;; *) continue ;; esac
    mesh_radio_dev "$mesh_radio" || continue
    dump="/tmp/linkcheck.meshpeers.${mesh_radio}.dump"
    case "$dumped" in
      *" $mesh_radio "*) ;;
      *) mesh_station_dump "$dev" "$dump" || continue ;;
    esac
    peers=$(mesh_peers "$mesh_radio" "$dump")
    [ -n "$peers" ] || continue
    pings=''
    for mac in $peers ; do
      ll=$(ll_of_mac "$mac") || continue
      k="$pdir/$dev.$(echo "$mac" | sed 's/://g')"
      rm -f "$k.ok"
      ( ping6 -c 2 -W 1 -w 3 -I "$dev" "$ll" >/dev/null 2>&1 \
        && : > "$k.ok" ) 200>&- &
      pings="$pings $!"
    done
    # nur auf die Pings: ein blankes wait wartete auch auf ein haengendes iw
    [ -n "$pings" ] && wait $pings
    anyok=0
    for mac in $peers ; do
      k="$pdir/$dev.$(echo "$mac" | sed 's/://g')"
      [ -e "$k.ok" ] && anyok=1
    done
    for mac in $peers ; do
      k="$pdir/$dev.$(echo "$mac" | sed 's/://g')"
      if [ -e "$k.ok" ] ; then
        if [ -e "$k.del" ] ; then
          last=$(cat "$k.last" 2>/dev/null)
          logger -s -t "neanderfunk-linkcheck" -p 5 \
            "[$checkgroup] $dev $mac answers again, $((now - ${last:-now}))s after station del"
          rm -f "$k.del" "$k.mute"
        fi
        rm -f "$k.miss" "$k.held"
        : > "$k.armed"
        continue
      fi
      # Abschnitt 6 kuemmert sich um ein ganz stummes Radio
      [ "$anyok" -eq 1 ] || continue
      if [ ! -e "$k.armed" ] ; then
        printf '%s\n' "$batn" | grep -q "$dev[[:space:]]*$mac" || continue
      fi
      # Nach dem Loeschen einmal melden, dass er noch schweigt; $k.del
      # bleibt, damit die spaetere Antwort mit Abstand gemeldet wird.
      if [ -e "$k.del" ] && [ ! -e "$k.mute" ] ; then
        logger -s -t "neanderfunk-linkcheck" -p 5 \
          "[$checkgroup] $dev $mac still silent after station del"
        : > "$k.mute"
      fi
      n=$(cat "$k.miss" 2>/dev/null) ; n=$(( ${n:-0} + 1 ))
      echo "$n" > "$k.miss"
      if [ "$n" -lt 2 ] && [ ! -e "$k.last" ] ; then
        logger -s -t "neanderfunk-linkcheck" -p 5 \
          "[$checkgroup] $dev $mac: ESTAB, no unicast answer (1st)"
        continue
      fi
      last=$(cat "$k.last" 2>/dev/null)
      if [ -n "$last" ] && [ $((now - last)) -lt 1800 ] ; then
        # einmal melden, nicht in jedem Lauf der Sperrzeit
        [ -e "$k.held" ] || logger -s -t "neanderfunk-linkcheck" -p 5 \
          "[$checkgroup] $dev $mac: silent again, deleted $((now - last))s ago, waiting"
        : > "$k.held"
        continue
      fi
      if [ "$dels" -ge 3 ] ; then
        # naechster Lauf; einmal melden
        [ -e "$k.held" ] || logger -s -t "neanderfunk-linkcheck" -p 5 \
          "[$checkgroup] $dev $mac: silent, 3 deletions this run already"
        : > "$k.held"
        continue
      fi
      ct=$(awk -v m="$mac" '/^Station /{s=($2==m)} s && /connected time/{print $3}' "$dump")
      if nf_iw /dev/null dev "$dev" station del "$mac" ; then
        logger -s -t "neanderfunk-linkcheck" -p 5 \
          "[$checkgroup] $dev $mac: ESTAB ${ct:-?}s, $n runs without unicast, station deleted"
        echo "$now" > "$k.last"
        : > "$k.del"
        rm -f "$k.miss" "$k.held" "$k.mute"
        dels=$((dels + 1))
      fi
    done
  done
fi

# Nur noch loggen, wenn sich der Zustand geaendert hat - sonst hoechstens
# stuendlich als Lebenszeichen. Siehe log_status() in common.sh: diese eine
# Zeile war mit rund 500 Bytes je Lauf der groesste laufende Posten im
# Logpuffer und hat damit genau die Meldungen verdraengt, die man nach einer
# Stoerung sucht.
log_status summary "${sigstring}" "${logstring}"
