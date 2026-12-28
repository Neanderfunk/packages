# SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
# SPDX-License-Identifier: BSD-3-Clause
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-setup-wifi
PKG_VERSION:=2
PKG_LICENSE:=BSD-3-Clause

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  TITLE:=Setup-WLAN setup.gluon_<MAC> im Config-Mode, ueber die site.conf einstellbar
  DEPENDS:=+gluon-setup-mode +iptables-zz-legacy +IPV6:ip6tables-zz-legacy
endef

define Package/$(PKG_NAME)/description
  Im Config-Mode ein AP setup.gluon_<letzte 4 Hex-Ziffern der primaeren
  MAC> in einer eigenen Bridge (198.51.100.1/24) mit einem dnsmasq, der
  jeden Namen mit dem Knoten beantwortet, damit Handys die Setup-Seite als
  Captive Portal oeffnen. site.conf setup_mode.wifi: start 'off' | 'boot' |
  'button' (kurzer Druck), security 'wpa2' | 'open' (open nur mit
  'button'), key (WPA2: Key plus erstes MAC-Byte), timeout in Sekunden.
  Ohne den Block: beim Boot, WPA2 freifunk_<byte>, aus nach 1200 s.
  SSH (TCP 22) ist aus diesem WLAN gesperrt, am Kabel nicht.
  Braucht den Firmware-Patch, der den ersten dnsmasq des Config-Mode an
  br-setup bindet.
endef

$(eval $(call BuildPackageGluon,$(PKG_NAME)))
