# SPDX-FileCopyrightText: 2023 kb-light, Michael Schwarz, Florian Maurer
# SPDX-License-Identifier: BSD-2-Clause
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-ap-timer
PKG_VERSION:=1
PKG_LICENSE:=BSD-2-Clause

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  TITLE:=Timer fuer das Client-WLAN, mit Seite im Config-Mode
  DEPENDS:=+gluon-core +gluon-web-admin +micrond
  # Fork von ff-ap-timer und ff-web-ap-timer (community-packages 91e5fa8),
  # zu einem Paket zusammengelegt. Gleiche Pfade (/etc/config/ap-timer,
  # micron.d, der Worker, beide Config-Mode-Dateien) und dieselbe uci-Config:
  # Ein Original zusammen mit diesem Paket liesse den Timer doppelt laufen.
  CONFLICTS:=ff-ap-timer ff-web-ap-timer
endef

define Package/$(PKG_NAME)/conffiles
/etc/config/ap-timer
endef

define Package/$(PKG_NAME)/description
  Schaltet das Client-WLAN nach festem Zeitplan ein und aus (taeglich,
  woechentlich, monatlich), mit einer Config-Mode-Seite fuer den taeglichen
  Plan. Mesh und privates WLAN bleiben unberuehrt.
endef

$(eval $(call BuildPackageGluon,$(PKG_NAME)))
