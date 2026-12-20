# SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
# SPDX-License-Identifier: BSD-3-Clause
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-status-page
PKG_VERSION:=2
PKG_LICENSE:=BSD-3-Clause

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  TITLE:=Uebersetzungen und Helfer fuer die Neanderfunk-Ergaenzungen der Statusseite
  DEPENDS:=+gluon-status-page +gluon-neighbour-info
endef

define Package/$(PKG_NAME)/description
  Uebersetzungskatalog fuer die Zeilen, die die Statusseiten-Patches von
  Neanderfunk hinzufuegen (gluon-patches-packages, status-page/):
  Temperatur, Offline-SSID und ihre Zaehler, zusaetzliche Hardware-Details.
  Das gepatchte Template liest sie mit i18n('neanderfunk-status-page'),
  Gluons eigener Katalog gluon-status-page bleibt also unberuehrt. Ohne
  dieses Paket fallen die Zeilen auf Englisch zurueck.

  Liefert ausserdem cgi-bin/dyn/gateway-name: den Hostnamen eines
  batman-Gateways, beim Gateway selbst ueber respondd erfragt (Patch
  statuspage-gateway-name). Ohne das zeigt die Seite wie bisher die MAC.
endef

$(eval $(call BuildPackageGluon,$(PKG_NAME)))
