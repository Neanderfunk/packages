# SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
# SPDX-License-Identifier: BSD-3-Clause
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-setup-mode
PKG_VERSION:=3
PKG_LICENSE:=BSD-3-Clause

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  TITLE:=Config-Mode auf einer Seite: Wizard und erweiterte Einstellungen, einmal speichern
  DEPENDS:=+gluon-config-mode-core +gluon-web-model +neanderfunk-config-mode-theme \
	+gluon-setup-mode +iptables-zz-legacy +IPV6:ip6tables-zz-legacy
endef

define Package/$(PKG_NAME)/description
  Ersetzt die Wizard-Seite des Config-Mode durch eine Seite mit dem Wizard
  und allen Formularen der "Erweiterten Einstellungen", gemeinsam
  gespeichert mit einem einzigen "Speichern & Neustarten": Alle Formulare
  gueltig, oder es wird nichts geschrieben; nur geaenderte Formulare werden
  geschrieben, der Wizard zuletzt. Die Formulare selbst sind die von Gluon
  und den Paketen; Informationen und Firmware-Upgrade bleiben eigene
  Seiten. Braucht neanderfunk-config-mode-theme (und damit
  -gluon-config-mode-theme). Ohne dieses Paket ist der normale Wizard
  zurueck.

  Beendet ausserdem einen vergessenen Setup-Mode nach 24 h von selbst
  (speichern und neu starten, derselbe Lock wie beim Wizard), schaltbar
  ueber site.conf setup_mode.autoexit und uci
  gluon-setup-mode.@setup_mode[0].autoexit(_timeout).

  LAN-Seite des Setup-Mode: Antwortet am Kabel schon ein DHCP-Server, holt
  sich der Knoten dort eine Adresse, statt selbst welche zu vergeben (site.conf
  setup_mode.lan). Braucht den Firmware-Patch setup-mode-lan.
endef

$(eval $(call BuildPackageGluon,$(PKG_NAME)))
