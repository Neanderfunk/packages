# SPDX-License-Identifier: BSD-3-Clause
# SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-shoutbox
PKG_VERSION:=6
PKG_LICENSE:=BSD-3-Clause

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/neanderfunk-shoutbox
  SECTION:=gluon
  CATEGORY:=Gluon
  TITLE:=Shoutbox auf dem Knoten, lokal und ueber MeshCore
  DEPENDS:=+gluon-core +gluon-status-page +uhttpd +ucode +ucode-mod-fs +ucode-mod-ubus +ucode-mod-uloop +ucode-mod-digest +ucode-mod-socket
  USERID:=shoutbox=818:shoutbox=818:dialout=20
  MAINTAINER:=Freifunk im Neanderland <projekt@neanderfunk.de>
endef

define Package/neanderfunk-shoutbox/conffiles
/etc/config/shoutbox
endef

define Package/neanderfunk-shoutbox/description
  Chat im Browser fuer das Freifunk-WLAN: ein Bereich auf diesem Knoten, einer
  fuer die ganze Freifunk-Domain. Mit einem MeshCore-Modul (USB-Companion) am
  Knoten kommen MeshCore-Kanaele dazu. Den USB-Treiber dafuer
  (kmod-usb-acm und andere) bringt die Geraeteauswahl der Firmware mit.
endef

# ubusd ueberspringt ACL-Dateien, die die Gruppe schreiben darf. Genau so liegen sie nach einem
# git checkout mit umask 002, und der Dienst startet dann nicht ("Unable to add ubus object").
define Package/neanderfunk-shoutbox/install
	$(call NfInstall,$(1))
	chmod 0644 $(1)/usr/share/acl.d/shoutbox_acl.json
endef

# Eigenes postinst, deshalb nicht BuildPackageGluon (setzt mit check_site.lua sein eigenes).
# Der zweite Teil laeuft nur beim Nachinstallieren am laufenden Knoten: OpenWrt hat den
# Dienst da schon gestartet, aber ubusd kennt seine Rechte noch nicht, und Firewall und
# Multicast-Filter sind noch zu. Netzwerk, WLAN und VPN bleiben unberuehrt.
define Package/neanderfunk-shoutbox/postinst
#!/bin/sh
(
$(call GluonCheckSite,check_site.lua)
) || exit 1
[ -z "$${IPKG_INSTROOT}" ] || exit 0
killall -HUP ubusd
/lib/gluon/upgrade/830-neanderfunk-shoutbox
uci commit firewall
/etc/init.d/firewall reload >/dev/null 2>&1
# Im gebauten Paket fehlt das Leerzeichen hinter "rule" (luasrcdiet), daher " *".
# Vorn einfuegen: Die Kette endet mit DROP. Beim naechsten Start ordnet Gluon sie selbst ein.
rule=$$(sed -n "s/^rule *'MULTICAST_OUT \(.*\)'/\1/p" /lib/gluon/ebtables/110-mcast-allow-shoutbox)
[ -z "$$rule" ] || {
	ebtables-tiny -D MULTICAST_OUT $$rule 2>/dev/null
	ebtables-tiny -I MULTICAST_OUT $$rule
}
/etc/init.d/shoutbox restart
exit 0
endef

# Beim Entfernen die eigenen Regeln wieder schliessen, sie stehen in /etc/config/firewall.
# Bei einem Upgrade des Pakets laeuft das nicht.
define Package/neanderfunk-shoutbox/prerm
#!/bin/sh
[ -z "$${IPKG_INSTROOT}" ] || exit 0
for zone in mesh loc_client; do
	uci -q delete firewall.$${zone}_shoutbox
	uci -q delete firewall.$${zone}_shoutbox_domain
done
uci commit firewall
/etc/init.d/firewall reload >/dev/null 2>&1
rule=$$(sed -n "s/^rule *'MULTICAST_OUT \(.*\)'/\1/p" /lib/gluon/ebtables/110-mcast-allow-shoutbox)
[ -z "$$rule" ] || ebtables-tiny -D MULTICAST_OUT $$rule 2>/dev/null
exit 0
endef

$(eval $(call BuildPackage,neanderfunk-shoutbox))
