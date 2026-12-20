# SPDX-License-Identifier: BSD-3-Clause
# SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-default-hostname
PKG_VERSION:=1
PKG_LICENSE:=BSD-3-Clause

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/neanderfunk-default-hostname
  TITLE:=Vorgabe-Hostname aus dem Modell-Kurznamen und den letzten vier Stellen der Node-ID
  DEPENDS:=+gluon-core
  MAINTAINER:=Neanderfunk <technik@neanderfunk.de>
endef

define Package/neanderfunk-default-hostname/description
  Neue Knoten bekommen <hostname_prefix><modell>-<letzte 4 der node_id>
  als ersten Hostnamen, z. B. "dias-WDR3600-1b8c" statt
  "dias-6466b3ce1b8c". Der Modell-Kurzname wird aus dem Gluon-Image-Namen
  abgeleitet. Braucht den Patch hostname/default-hostname aus
  gluon-patches-packages, durch den gluon.util.default_hostname() dieses
  Modul aufruft; ohne den Patch tut das Paket nichts. Bestehende Knoten
  behalten ihren Hostnamen.
  Bei Multidomain kommt der Praefix aus neanderfunk_hostname_prefix in der
  Domain-Datei (sonst aus dem siteweiten hostname_prefix), und bei der
  Ersteinrichtung tauscht der Wizard den Praefix im Knotennamen, wenn sich
  die Domain-Auswahl aendert (im Browser und beim Absenden).
  Geschrieben fuer Gluon 2025.1.
endef

$(eval $(call BuildPackageGluon,neanderfunk-default-hostname))
