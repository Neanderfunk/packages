# SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
# SPDX-License-Identifier: BSD-3-Clause
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-legacy-migrate
PKG_VERSION:=1
PKG_LICENSE:=BSD-3-Clause

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  TITLE:=Konfigurationen alter Gluon-Versionen (2015.1 bis 2020.x) beim Sprung auf 2021.1 migrieren
  DEPENDS:=+gluon-core
endef

define Package/$(PKG_NAME)/description
  Upgrade-Skript, das die Migrationen der Konfiguration nachholt, die Gluon
  vor 2021.1 entfernt hat (gluon-simple-tc, alte Firewall-Zonen, sysctl.conf),
  und eine fremde Autoupdater-Branch auf den Default der Site setzt. Backport
  des Pakets aus v2025.1.x.
endef

$(eval $(call BuildPackageGluon,$(PKG_NAME)))
