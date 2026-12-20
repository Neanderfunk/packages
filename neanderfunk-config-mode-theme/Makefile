# SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
# SPDX-License-Identifier: BSD-3-Clause
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-config-mode-theme
PKG_VERSION:=2
PKG_LICENSE:=BSD-3-Clause

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  TITLE:=Config-Mode-Theme: responsiv, Dark Mode, Freifunk-Farben
  DEPENDS:=+gluon-core +gluon-web
  PROVIDES:=gluon-config-mode-theme
endef

define Package/$(PKG_NAME)/description
  Ersetzt gluon-config-mode-theme: Layout und Stylesheet des Config-Mode,
  responsiv bis zur Handybreite, mit einem Dark Mode, der dem Browser folgt.
  Gilt fuer jede Seite, die ueber das Layout geht: Wizard, erweiterte
  Einstellungen, Informationen, Firmware-Upgrade und die Fehlerseiten.
  Beide Pakete liefern view/theme/layout.html, die Site muss Gluons Theme
  also abwaehlen: packages {'-gluon-config-mode-theme', '$(PKG_NAME)'}.
endef

$(eval $(call BuildPackageGluon,$(PKG_NAME)))
