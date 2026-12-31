# SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
# SPDX-License-Identifier: BSD-3-Clause
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-legacy-migrate
PKG_VERSION:=7
PKG_LICENSE:=BSD-3-Clause

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  TITLE:=Configs alter Gluon-Versionen (2015.1 bis 2021.1) beim Sprung auf 2025.1 migrieren
  DEPENDS:=+gluon-core
endef

define Package/$(PKG_NAME)/description
  Upgrade-Skripte, die die Config-Migrationen nachholen, die Gluon entfernt
  hat (hwmode zu band, Mesh auf WAN/LAN zu Rollen, VPN-Schalter und
  Bandbreitenlimit, IBSS-Mesh, preserve_channels, alte Firewall-Zonen,
  sysctl.conf, fremde Autoupdater-Branches), auf dem TL-WR1043ND v4 eine
  falsch gespeicherte MAC ersetzen und auf x86 LAN/WAN an die
  Netzwerkkarte binden (PCI-Pfad und Hardware-MAC) statt an ethN.
endef

$(eval $(call BuildPackageGluon,$(PKG_NAME)))
