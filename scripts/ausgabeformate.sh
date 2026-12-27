#!/bin/sh
# SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
# SPDX-License-Identifier: BSD-3-Clause
#
# Gibt die Befehlsausgaben aus, die unsere Pakete zerlegen, um sie zwischen
# zwei Gluon-Versionen zu vergleichen (docs/versionswechsel-pruefung.md).
# Vom Rechner aus, je Knoten eine Datei:
#   ssh root@<knoten> 'cat > /tmp/af.sh; sh /tmp/af.sh; rm /tmp/af.sh' \
#       < scripts/ausgabeformate.sh | cat -A > <version>-<knoten>.txt
# Nur auf Testgeraeten: scannt das WLAN und legt kurz eine eigene
# ebtables-Kette an. Aendert keine Konfiguration. Die Ausgabe enthaelt
# Adressen und Namen des Knotens, also nicht veroeffentlichen.
#
# "cat -A" gibt es in der busybox nicht, deshalb erst auf dem Rechner.

h(){ echo; echo "#### $1"; }
h "batctl -v"; batctl -v
for c in "n" "n -H" "gwl" "gwl -H" "if" "o" "tg" "tg -H" "tl -H" "hp"; do h "batctl $c"; batctl $c 2>&1 | head -4 | cut -c1-150; done
i=$(batctl if | sed -n 's/^\([^: ]*\):.*/\1/p' | head -1); h "batctl hardif hop_penalty"; batctl hardif $i hop_penalty
h "ip -6 -o addr global"; ip -6 -o addr show dev br-client scope global | head -2
h "ip -o addr"; ip -o addr show dev br-client | head -3
h "ip -6 addr to"; ip -6 addr show to fe80::/10 dev br-client | head -4
h "ip -4 addr"; ip -4 addr show dev br-client | head -4
h "ip -4 route get"; ip -4 route get 1.1.1.1
h "brctl show"; brctl show | head -6
h "brctl showmacs"; brctl showmacs br-client | head -4
h "iw dev"; iw dev | head -14
h "iw station"; for d in mesh0 mesh1; do iw dev $d station dump | head -14; done | head -14
h "swconfig list"; swconfig list 2>&1 | head -3
h "swconfig arl"; swconfig dev switch0 get arl_table 2>&1 | head -4
h "swconfig link"; swconfig dev switch0 port 0 get link 2>&1
h "swconfig show"; swconfig dev switch0 show 2>&1 | grep -E "link:|ports:|VLAN" | head -12
h "netstat"; netstat -anup 2>/dev/null | head -5
h "df -k"; df -k /tmp /overlay
h "ps"; ps | sed -n '1,3p'; ps w | grep -E "hostapd|dropbear|respondd|logread" | grep -v grep | cut -c1-120
h "nslookup"; nslookup openwrt.org 2>&1 | head -12
h "nslookup txt"; nslookup -type=txt AS3320.asn.cymru.com 2>&1 | head -8
h "ebtables-tiny"; for c in INPUT OUTPUT FORWARD; do ebtables-tiny -L $c 2>&1 | head -6; done
h "logread"; logread -l 200 | tail -2 | cut -c1-120
h "dmesg"; dmesg | head -2
h "uci show"; uci -q show wireless | grep -E "=wifi-(iface|device)$" ; uci -q show gluon | grep -E "=interface$|\.role=" ; uci -q show network | grep gluon_preserve; uci -q show autoupdater | grep "\.name="
h "uci changes"; uci -q changes 2>&1 | grep -vE "key|passw" | head -5; uci -q -P /tmp/uci.fmt set linkcheck.fmttest=check; uci -q -P /tmp/uci.fmt set linkcheck.fmttest.x='a b'; uci -q -P /tmp/uci.fmt changes linkcheck; rm -rf /tmp/uci.fmt
h "ubus interface"; ubus call network.interface.client status | head -c 300; ubus call network.interface.wan status | jsonfilter -e '@["ipv4-address"][0].address' -e '@.proto' -e '@.up'
h "iwinfo"; iwinfo client0 info; iwinfo client0 txpowerlist | tail -2; iwinfo nl80211 phyname radio0; iwinfo client0 assoclist | head -3
h "ethtool"; ethtool -r nixda 2>&1 | head -2
h "uclient"; uclient-fetch -q -T 5 -O - http://nixda.invalid/ 2>&1 | head -2; echo "rc $?"
h "wg"; wg show 2>&1 | grep -v -i key | head -4
h ebtables; ebtables-tiny -N FMTTEST; ebtables-tiny -A FMTTEST -p 0x4305 --logical-in br-nixda -j DROP; ebtables-tiny -A FMTTEST -p 0x4305 -i nixda0 -j DROP; ebtables-tiny -A FMTTEST -p 0x4305 --logical-out br-nixda -j DROP;  ebtables-tiny -A FMTTEST -p 0x4305 -o nixda0 -j DROP; ebtables-tiny -L FMTTEST; ebtables-tiny -F FMTTEST; ebtables-tiny -X FMTTEST; ebtables-tiny -L 2>/dev/null | grep -c FMTTEST
h "nslookup rev"; nslookup 9.9.9.9
h "iw phy"; for p in /sys/class/ieee80211/*; do iw phy ${p##*/} info | grep -nE "dfs|DFS|Band|MHz|radar|disabled|no IR|Coverage|AP/VLAN|TX/TSF" | head -14; done
h "iw station"; for d in mesh0 mesh1; do iw dev $d station dump 2>/dev/null | head -45; done | head -45
h "iw scan"; for d in mesh0; do iw dev $d scan lowpri passive 2>&1 | head -12; done
h hostapd; strings /usr/sbin/hostapd /usr/sbin/wpad 2>/dev/null | grep -i "DFS is required"; logread | grep hostapd | head -3; ls -la /var/run/hostapd /var/run/*.pid 2>/dev/null | head -20
h ps; for p in /proc/[0-9]*; do c=$(cat $p/comm 2>/dev/null); case "$c" in hostapd|respondd|dropbear|logread|ujail|dnsmasq|uhttpd|micrond|odhcp6c|tunneldigger) echo "$c | $(tr '\0' ' ' < $p/cmdline | cut -c1-110)";; esac; done
h panik; cat /proc/sys/kernel/panic_on_oops /proc/sys/kernel/panic
h module; for m in ath ath9k ath10k_core mt76; do f=$(ls /lib/modules/*/$m.ko 2>/dev/null) && grep -aoE "[ -~]*(alloc of size|became corrupted|restarting hardware)[ -~]*" $f; done
h ende
