# Uplink ueber das Mesh-VPN (Check mesh_vpn). Wird von linkcheck.sh eingelesen.
#
# Bis Version 5 zaehlten batinterfaces und batman_originators das
# verschwundene mesh-vpn mit, und die Antwort war ein WLAN-Neustart. Der kann
# einen toten Uplink nicht heilen und trennt dabei die Nachbarn, ueber die der
# Knoten noch am Netz haengt. Hier eine eigene Stufenfolge, von innen nach
# aussen. Die Zeiten sind gesetzt, nicht gemessen, und stehen in
# linkcheck.settings (Minuten, 0 schaltet eine Stufe ab):
#
#                       VPN lief seit dem Boot    VPN lief noch nie
#                       ("lost"), Zeit ab dem     ("never up"), Zeit
#                       letzten guten Lauf        ab dem Boot
#   melden              beim ersten Lauf          -
#   tunneldigger neu    vpn_tunneldigger_min 10   - (*)
#   WAN neu             vpn_wan_min 15            vpn_wan_min 15, dann alle
#                                                 vpn_wan_repeat_min 60
#   WAN-Port aus/an     vpn_port_min 20           vpn_port_min 20, einmal
#   Reboot              vpn_reboot_min 30, ab     nie
#                       reboot_uptime_min 60
#
# (*) Gluons tunneldigger-watchdog startet ohne VPN-Nachbarn ohnehin alle 5
# Minuten neu, sobald br-wan eine IPv4 hat. Die eigene Stufe raeumt zusaetzlich
# Prozesse weg, die auf das Ende durch procd nicht hoeren.
#
# Je Lauf hoechstens eine Stufe. Ein Tunnel mit Nachbarn wird nie angefasst,
# ein abgeschaltetes VPN auch nicht. "never up" rebootet nie: Dann ist meist
# nichts angeschlossen oder das VPN am Anschluss gesperrt.

VPN_ST=/tmp/linkcheck.mesh_vpn

vpn_log() {
  logger -s -t "neanderfunk-linkcheck" -p 5 "[mesh_vpn] $1"
}

# frisch nachsehen: zwischen dem Anfang des Laufs und einem Eingriff koennen
# Minuten liegen
vpn_neighbour() {
  batctl n 2>/dev/null | awk '$1 == "mesh-vpn" {f=1} END {exit !f}'
}

vpn_enabled() {
  nf_true "$(uci -q get gluon.mesh_vpn.enabled)" || return 1
  # ohne Abschnitt (anderer VPN-Provider) gilt Gluons Schalter allein
  nf_false "$(uci -q get tunneldigger.mesh_vpn.enabled)" && return 1
  return 0
}

# Stufe faellig? Eine Minute Spielraum, linkcheck startet um bis zu 29 s
# versetzt.
vpn_due() { # $1: uci-Key $2: Default $3: Sekunden ohne VPN
  nf_minutes "$1" "$2"
  [ "$NF_VAL" -gt 0 ] && [ $(($3 + 60)) -ge $((NF_VAL * 60)) ]
}

vpn_restart_tunneldigger() {
  local n=0
  /etc/init.d/tunneldigger stop
  while [ $n -lt 5 ] && nf_running tunneldigger ; do sleep 1 ; n=$((n + 1)) ; done
  nf_running tunneldigger && kill -9 $(nf_pids tunneldigger) 2>/dev/null
  /etc/init.d/tunneldigger start
}

# Die Kabelports von br-wan. Nicht dabei: WLAN (privates WLAN haengt auch in
# br-wan), VLANs und Ports, auf denen noch etwas anderes sitzt (WAN und LAN am
# selben Port).
vpn_wan_ports() {
  local p u
  for p in /sys/class/net/br-wan/brif/* ; do
    p="/sys/class/net/${p##*/}"
    [ -e "$p/phy80211" ] && continue
    [ -e "$p/phydev" ] || [ -e "$p/device" ] || continue
    for u in "$p"/upper_* ; do
      [ -e "$u" ] && [ "${u##*/}" != upper_br-wan ] && continue 2
    done
    echo "${p##*/}"
  done
}

# Link der Buchsen hinter einem Switch mit swconfig: up, down oder nichts.
# eth0 oder eth0.2 meldet dort immer Link, denn am Netdev haengt der Switch und
# nicht das Kabel. Welche Buchsen dazugehoeren, steht im VLAN des Switches.
# "down" nur, wenn das jede Buchse ausdruecklich sagt.
vpn_switch_link() { # $1: Port in br-wan, etwa eth0 oder eth0.2
  local i=0 sw v ports cpu cpus n p vid='' all='' down=''
  [ -x /sbin/swconfig ] || return
  case "$1" in *.*) vid="${1#*.}" ;; esac
  while sw="$(uci -q get "network.@switch_vlan[$i].device")" ; do
    v="$(uci -q get "network.@switch_vlan[$i].vid")" ||
      v="$(uci -q get "network.@switch_vlan[$i].vlan")"
    ports="$(uci -q get "network.@switch_vlan[$i].ports")"
    i=$((i + 1))
    [ -n "$vid" ] && [ "$v" != "$vid" ] && continue
    cpu="$(jsonfilter -i /etc/board.json \
      -e "@.switch[\"$sw\"].ports[@.device=\"${1%%.*}\"].num" 2>/dev/null)"
    [ -n "$cpu" ] || continue
    # ohne VLAN am Netdev zaehlt nur der CPU-Port ohne Tag
    case " $ports " in
      *" $cpu "*) ;;
      *" ${cpu}t "*) [ -n "$vid" ] || continue ;;
      *) continue ;;
    esac
    cpus=" $(echo $(jsonfilter -i /etc/board.json \
      -e "@.switch[\"$sw\"].ports[@.device].num" 2>/dev/null)) "
    for p in $ports ; do
      n="${p%[t*]}"
      case "$cpus" in *" $n "*) continue ;; esac
      all=1
      case "$(swconfig dev "$sw" port "$n" get link 2>/dev/null)" in
        *link:up*) echo up ; return ;;
        *link:down*) [ -n "$down" ] || down=1 ;;
        *) down=0 ;;
      esac
    done
  done
  [ -n "$all" ] && [ "$down" = 1 ] && echo down
}

# Ohne Link am Kabel hilft ein neues DHCP nicht. Nur wenn die Ports das sicher
# sagen: Ist ueber keinen etwas bekannt, gilt der Link als vorhanden.
vpn_wan_link() {
  local p c ports seen=''
  ports=" $(echo $(vpn_wan_ports)) "
  for p in /sys/class/net/br-wan/brif/* ; do
    p="${p##*/}"
    case "$(vpn_switch_link "$p")" in
      up) return 0 ;;
      down) seen=1 ; continue ;;
    esac
    case "$ports" in *" $p "*) ;; *) continue ;; esac
    c=0
    read -r c 2>/dev/null < "/sys/class/net/$p/carrier"
    [ "$c" = 1 ] && return 0
    seen=1
  done
  [ -z "$seen" ]
}

# DHCP von vorn: Endet der DHCP-Client, setzt netifd das Interface neu auf.
# ifup naehme ein privates WLAN in br-wan fuer etwa 5 s mit weg (gemessen), an
# einem Anschluss mit gesperrtem VPN jede Stunde. Nur ohne DHCP-Client, also
# bei statischem WAN oder wenn das Interface unten ist, kommt ifup.
vpn_restart_wan() {
  local i c p pids
  for i in wan:udhcpc wan6:odhcp6c ; do
    c="${i#*:}" ; i="${i%:*}" ; pids=''
    for p in $(nf_pids "$c") ; do
      grep -q br-wan "/proc/$p/cmdline" 2>/dev/null && pids="$pids $p"
    done
    if [ -z "$pids" ] ; then
      ifup "$i"
      continue
    fi
    kill $pids 2>/dev/null
    sleep 2
    for p in $pids ; do
      grep -q br-wan "/proc/$p/cmdline" 2>/dev/null && kill -9 "$p"
    done
  done
}

vpn_step_wan() { # $1: Vorspann fuers Log
  # kein Port mit der Rolle uplink. Nicht nach br-wan fragen: Die fehlt auch,
  # wenn das WAN nur unten ist, und dann wird die Stufe gebraucht.
  [ -n "$(uci -q get network.wan.ifname)" ] || return 1
  echo "$NF_UP" > "$VPN_ST.wan"
  if ! vpn_wan_link ; then
    [ -e "$VPN_ST.nolink" ] || vpn_log "$1, WAN restart skipped: no link on the WAN port"
    : > "$VPN_ST.nolink"
    return 1
  fi
  rm -f "$VPN_ST.nolink"
  vpn_log "$1, restarting WAN"
  nf_event "[mesh_vpn]" wan
  vpn_restart_wan
  echo wan > "$VPN_ST.last"
}

vpn_step_port() { # $1: Vorspann fuers Log
  local p ports=''
  : > "$VPN_ST.port"
  # Port am Switch ohne Kabel: eth0 aus und an erreicht die Buchse nicht
  for p in $(vpn_wan_ports) ; do
    [ "$(vpn_switch_link "$p")" = down ] || ports="$ports $p"
  done
  [ -n "$ports" ] || return 1
  vpn_log "$1, resetting WAN port $(echo $ports)"
  nf_event "[mesh_vpn]" port
  # nicht "ethtool -r": das ist in den Images nicht drin
  for p in $ports ; do
    ip link set "$p" down
    sleep 2
    ip link set "$p" up
  done
  echo port > "$VPN_ST.last"
}

vpn_step_reboot() { # $1: Vorspann fuers Log
  if ! uptime_ok ; then
    [ -e "$VPN_ST.held" ] || no_action_yet "[mesh_vpn] $1"
    : > "$VPN_ST.held"
    return
  fi
  vpn_log "$1, rebooting!"
  nf_reboot_log "[mesh_vpn] $1"
  sleep 10
  autoupdater_running && exit
  nf_reboot_hard
  exit
}

vpn_forget() {
  rm -f "$VPN_ST.lost" "$VPN_ST.last" "$VPN_ST.held" "$VPN_ST.nolink" \
    "$VPN_ST.tunneldigger" "$VPN_ST.wan" "$VPN_ST.port"
}

vpn_check() { # $1: Nachbarn ueber mesh-vpn zu Beginn des Laufs
  local good gone last text wan
  nf_uptime
  if [ "$1" -ge 1 ] ; then
    last=''
    [ -e "$VPN_ST.last" ] && read -r last < "$VPN_ST.last"
    if [ -e "$VPN_ST.lost" ] ; then
      read -r good < "$VPN_ST.good"
      vpn_log "lost: VPN uplink back after $((NF_UP - good))s, last step: ${last:-none}"
    elif [ ! -e "$VPN_ST.good" ] && [ -n "$last" ] ; then
      vpn_log "never up: first VPN uplink ${NF_UP}s after boot, last step: $last"
    fi
    vpn_forget
    echo "$NF_UP" > "$VPN_ST.good"
    return
  fi
  if ! vpn_enabled ; then
    vpn_forget
    rm -f "$VPN_ST.good"
    return
  fi
  # Der Tunnel steht, nur batman kennt ihn nicht: Darum kuemmert sich
  # mesh_batman, tunneldigger oder WAN neu zu starten hilft da nicht.
  case "$batman_missing" in
    *' mesh-vpn '*) return ;;
  esac
  vpn_neighbour && return

  if [ ! -e "$VPN_ST.good" ] ; then
    text="never up: no VPN uplink ${NF_UP}s after boot"
    if [ ! -e "$VPN_ST.port" ] && vpn_due vpn_port_min 20 "$NF_UP" ; then
      vpn_step_port "$text" && return
    fi
    if [ -e "$VPN_ST.wan" ] ; then
      read -r wan < "$VPN_ST.wan"
      vpn_due vpn_wan_repeat_min 60 $((NF_UP - wan)) || return
    fi
    vpn_due vpn_wan_min 15 "$NF_UP" && vpn_step_wan "$text"
    return
  fi

  read -r good < "$VPN_ST.good"
  gone=$((NF_UP - good))
  text="lost: no VPN uplink for ${gone}s"
  if [ ! -e "$VPN_ST.lost" ] ; then
    : > "$VPN_ST.lost"
    vpn_log "$text"
    nf_event "[mesh_vpn]" reported
    return
  fi
  if [ ! -e "$VPN_ST.tunneldigger" ] && vpn_due vpn_tunneldigger_min 10 "$gone" &&
      uci -q get tunneldigger.mesh_vpn >/dev/null ; then
    # laeuft der Watchdog gerade, im naechsten Lauf
    nf_running tunneldigger-wa && return
    : > "$VPN_ST.tunneldigger"
    vpn_log "$text, restarting tunneldigger"
    nf_event "[mesh_vpn]" tunneldigger
    vpn_restart_tunneldigger
    echo tunneldigger > "$VPN_ST.last"
    return
  fi
  if [ ! -e "$VPN_ST.wan" ] && vpn_due vpn_wan_min 15 "$gone" ; then
    vpn_step_wan "$text" && return
  fi
  if [ ! -e "$VPN_ST.port" ] && vpn_due vpn_port_min 20 "$gone" ; then
    vpn_step_port "$text" && return
  fi
  vpn_due vpn_reboot_min 30 "$gone" && vpn_step_reboot "$text"
}
