# SPDX-License-Identifier: BSD-3-Clause
# SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-domain-from-legacy
PKG_VERSION:=3
PKG_LICENSE:=BSD-3-Clause

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/neanderfunk-domain-from-legacy
  TITLE:=Mesh-Domain eines Knotens waehlen, der von einer Single-Domain-Firmware kommt
  DEPENDS:=+gluon-core
  MAINTAINER:=Neanderfunk <technik@neanderfunk.de>
endef

define Package/neanderfunk-domain-from-legacy/description
  Beim ersten Upgrade von einer Single-Domain- auf eine Multidomain-Firmware
  hat Gluon kein gluon.core.domain und faellt auf default_domain zurueck.
  Dieses Paket erkennt die alte Domain aus der vorherigen Konfiguration
  (Mesh-ID, ersatzweise die next_node-IPv4-Adresse) durch Vergleich mit den
  Domain-Dateien im Image und setzt gluon.core.domain, bevor Gluons
  005-set-domain laeuft. Tut nichts auf Single-Domain-Images und sobald
  eine Domain gesetzt ist. Geschrieben fuer Gluon 2025.1.
endef

$(eval $(call BuildPackageGluon,neanderfunk-domain-from-legacy))
