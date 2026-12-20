# SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
# SPDX-License-Identifier: BSD-3-Clause
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-status-page
PKG_VERSION:=1
PKG_LICENSE:=BSD-3-Clause

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  TITLE:=Hostname des Gateways für die Neanderfunk-Statusseite
  DEPENDS:=+gluon-status-page +gluon-neighbour-info
endef

define Package/$(PKG_NAME)/description
  Liefert cgi-bin/dyn/gateway-name: den Hostnamen eines batman-Gateways,
  per respondd beim Gateway selbst erfragt (Patch status-page/
  statuspage-neanderfunk in gluon-patches-packages v2021.1.x). Ohne ihn zeigt
  die Seite wie bisher die MAC. Anders als in v2025.1.x kein
  Übersetzungskatalog: Das Image der Sackgasse ist nur englisch.
endef

$(eval $(call BuildPackageGluon,$(PKG_NAME)))
