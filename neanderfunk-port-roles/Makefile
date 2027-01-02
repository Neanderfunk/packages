# SPDX-License-Identifier: BSD-3-Clause
# SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-port-roles
PKG_VERSION:=4
PKG_LICENSE:=BSD-3-Clause

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/neanderfunk-port-roles
  TITLE:=Eine Rolle pro Netzwerk-Port, und wie kabelgebundene Mesh-Ports verbunden werden
  DEPENDS:=+gluon-core +gluon-web-admin
  MAINTAINER:=Neanderfunk <technik@neanderfunk.de>
endef

define Package/neanderfunk-port-roles/description
  Eine Seite "Ports" in den erweiterten Einstellungen des Config-Mode: eine
  Rolle pro Netzwerk-Port (Uplink, Mesh, Client, keine) bei DSA-Switches und
  getrennten Netzwerk-Interfaces, dazu VLANs pro Port. Es aendert sich
  nichts, bis jemand einen Port auf eine andere Rolle als die seiner Gruppe
  setzt; dann bekommt dieser Port eine eigene Section gluon.iface_<port>
  (dasselbe Schema wie der Befehl portrole), und zurueckgesetzt kommt er
  wieder in die Gruppe. Ports hinter swconfig behalten eine Rolle pro
  Gruppe; nur auf Archer C7 v2/v4/v5, A7 v5 und C5 v1 gehen die LAN-Ports
  einzeln, mit eigenen VLANs im Switch.
  gluon.port_roles.mesh_mode waehlt, wie LAN-Ports mit der Rolle Mesh
  verbunden werden: isolate (Gluons eigener Weg, der Default), bridge,
  separate (eine Bridge und ein batman-adv-Interface pro Port) oder auto
  (isolate, wo der Switch das in Hardware kann, also mt7530/qca8k auf
  Kernel 6.6, sonst separate).
  Geschrieben fuer Gluon 2025.1.
endef

$(eval $(call BuildPackageGluon,neanderfunk-port-roles))
