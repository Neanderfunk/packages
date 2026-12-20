# SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
# SPDX-License-Identifier: BSD-3-Clause
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-setup-mode
PKG_VERSION:=1
PKG_LICENSE:=BSD-3-Clause

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  TITLE:=Config-Mode auf einer Seite: Wizard und erweiterte Einstellungen, ein Speichern
  DEPENDS:=+gluon-config-mode-core +gluon-web-model +neanderfunk-config-mode-theme
endef

define Package/$(PKG_NAME)/description
  Ersetzt die Wizard-Seite des Config-Mode durch eine Seite mit dem Wizard
  und jedem Formular aus "Erweiterte Einstellungen", gemeinsam gespeichert
  mit einem einzigen "Speichern & Neustarten": Alle Formulare gültig oder
  nichts wird geschrieben, nur geänderte Formulare werden geschrieben, der
  Wizard zuletzt. Die Formulare selbst sind die von Gluon und den Paketen;
  Informationen und Firmware-Upgrade bleiben eigene Seiten. Braucht
  neanderfunk-config-mode-theme (und damit -gluon-config-mode-theme). Ohne
  dieses Paket ist der normale Wizard wieder da.

  Beendet außerdem einen vergessenen Setup-Mode nach 24 h von selbst
  (Speichern und Neustart, derselbe Lock wie beim Wizard), schaltbar über
  site.conf setup_mode.autoexit und uci
  gluon-setup-mode.@setup_mode[0].autoexit(_timeout).
endef

$(eval $(call BuildPackageGluon,$(PKG_NAME)))
