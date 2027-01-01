# Mesh-Interfaces, die netifd fuer "up" haelt, die aber nicht in batman haengen
# (Check mesh_batman). Wird von linkcheck.sh eingelesen.
#
# Gluon haengt ein Interface mit "renew" von gluon_bat0 in batman ein und nimmt
# dafuer die Sperre /var/lock/gluon_bat0.lock. Stirbt die Shell, die sie haelt
# (Absturz, Speichermangel), haelt der Prozess "lock" sie weiter fest, und jedes
# spaetere Einhaengen wartet fuer immer: netifd meldet das Interface als up,
# batman kennt es nicht. tunneldigger oder WLAN neu zu starten hilft dagegen
# nicht. Nachgestellt am 01.01.2027 mit einer von Hand gehaltenen Sperre; sie
# zu loesen brachte alles binnen 2 s zurueck.
#
# Kein Scharfschalten: Das Interface steht ja, der Fehler liegt auf dem Knoten,
# und er kann seit dem Boot bestehen. Je Interface gezaehlt, alle 5 Minuten:
#   1  melden
#   2  haengende Sperre loesen, gluon_bat0 renew; auch in der ersten Stunde,
#      denn betroffen ist nur, was ohnehin nicht laeuft
#   3  Reboot, ab reboot_uptime_min

BAT0_LOCK=/var/lock/gluon_bat0.lock

batman_repair() {
  local n=0 pid old=''
  # Hinter der haengenden Sperre koennen weitere Wartende ohne Eltern stehen.
  # Ein lebender Halter ist in Sekunden fertig, deshalb wird nur geloest, wer
  # sie zwei Sekunden spaeter noch haelt.
  while [ $n -lt 10 ] ; do
    n=$((n + 1))
    if lock -n "$BAT0_LOCK" 2>/dev/null ; then
      lock -u "$BAT0_LOCK"
      break
    fi
    pid=''
    read -r pid < "$BAT0_LOCK"
    if [ -n "$pid" ] && [ "$pid" = "$old" ] ; then
      logger -s -t "neanderfunk-linkcheck" -p 5 "[mesh_batman] releasing stale gluon_bat0.lock"
      lock -u "$BAT0_LOCK"
      old=''
    else
      old="$pid"
    fi
    sleep 2
  done
  # kehrt sofort zurueck, das Einhaengen laeuft in netifd
  ubus -t 10 call network.interface.gluon_bat0 renew >/dev/null 2>&1
}

batman_check() { # setzt batman_missing
  local i f n batnow st=/tmp/linkcheck.mesh_batman repair='' reboot=''
  batman_missing=' '
  # frisch, nicht vom Anfang des Laufs: ein Tunnel kann gerade erst gekommen
  # sein
  batnow=" $(batctl if 2>/dev/null | awk -F: '{printf "%s ", $1}')"
  for i in $(ubus -t 10 call network.interface dump 2>/dev/null |
      jsonfilter -e '@.interface[@.proto="gluon_mesh" && @.up=true].l3_device' 2>/dev/null) ; do
    case "$batnow" in
      *" $i "*) ;;
      *) batman_missing="$batman_missing$i " ;;
    esac
  done
  # wieder da oder nicht mehr up: Strikes vergessen
  for f in $st.*.1 ; do
    [ -e "$f" ] || continue
    i="${f#$st.}" ; i="${i%.1}"
    case "$batman_missing" in
      *" $i "*) ;;
      *)
        logger -s -t "neanderfunk-linkcheck" -p 5 "[mesh_batman] $i: recovered"
        unstrike "$st.$i"
        ;;
    esac
  done
  for i in $batman_missing ; do
    n=$(strike "$st.$i")
    logger -s -t "neanderfunk-linkcheck" -p 5 "[mesh_batman] $i is up, but not in batman ($n)"
    case "$n" in
      1) nf_event "[mesh_batman]" reported ;;
      2) repair=1 ;;
      *) rm -f "$st.$i.$n" ; reboot="$i" ;;
    esac
  done
  if [ -n "$repair" ] ; then
    nf_event "[mesh_batman]" batman
    batman_repair
  fi
  [ -n "$reboot" ] || return 0
  if ! uptime_ok ; then
    no_action_yet "[mesh_batman] $reboot is not in batman"
    return 0
  fi
  logger -s -t "neanderfunk-linkcheck" -p 5 "[mesh_batman] $reboot is still not in batman, rebooting!"
  nf_reboot_log "[mesh_batman] $reboot is up, but not in batman"
  sleep 10
  autoupdater_running && exit
  nf_reboot_hard
  exit
}
