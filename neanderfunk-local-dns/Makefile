# SPDX-License-Identifier: BSD-3-Clause
# SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-local-dns
PKG_VERSION:=1
PKG_LICENSE:=BSD-3-Clause

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/neanderfunk-local-dns
  TITLE:=Feste DNS-Namen der Domain, die der Knoten selbst beantwortet
  DEPENDS:=+gluon-core
  MAINTAINER:=Freifunk im Neanderland <projekt@neanderfunk.de>
endef

define Package/neanderfunk-local-dns/description
  Traegt die Namen aus neanderfunk_local_dns der Domain in den dnsmasq des
  Knotens ein. Clients loesen sie damit auch ohne Verbindung zum Supernode
  auf. Ohne diesen Schluessel in der Domain tut das Paket nichts.
endef

$(eval $(call BuildPackageGluon,neanderfunk-local-dns))
