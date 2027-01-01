# SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
# SPDX-License-Identifier: BSD-3-Clause
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-respondd
PKG_VERSION:=4
PKG_LICENSE:=BSD-3-Clause

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  TITLE:=respondd-Modul: Hardware, Radios, Offline-SSID, Ethernet-Links, Speicherdruck, Temperaturen, ddhcpd
  DEPENDS:=+gluon-respondd +libiwinfo +libjson-c +libbatadv +libnl-tiny
endef

define Package/$(PKG_NAME)/description
  Ergaenzt "neanderfunk" in respondd nodeinfo (CPU-Modell, Flash-Groesse,
  BIOS, preserve_channels) und statistics (pro Radio aktueller Kanal,
  HT-Modus, SSID, Sendeleistung, Land und Mesh-Zustand; die
  Offline-SSID-Zaehler von neanderfunk-ssid-changer; Link, Geschwindigkeit,
  Duplex und ein Hinweis auf beschaedigte Kabel pro Ethernet-Port;
  Speicherdruck: MemAvailable, Page-Cache-Refaults, Forks und zram, 60 s
  gecacht; SoC- und WLAN-Chip-Temperaturen, wo die Hardware Sensoren hat,
  10 s gecacht; Bloecke, Leases und Zaehler von neanderfunk-ddhcpd ueber
  dessen Control-Socket, 10 s gecacht; lokale IPv4-Clients: aktive lokale
  batman-adv-Clients wie in clients.total mit einer Adresse aus dem
  DAT-Cache, der ARP-Tabelle oder einem eigenen ddhcpd-Lease, aufgeteilt
  nach dem ddhcpd-Bereich der Domain, 10 s gecacht; was
  neanderfunk-domainhelper gerade tut (Domainbruecke, follow, island,
  letzter Domainwechsel), nur solange etwas zutrifft; Eingriffe der Checks
  von hotfix, linkcheck und wifi-blackout als Zaehler). In C geschrieben,
  damit es billig bleibt: Die Statusseite fragt statistics alle 3 Sekunden
  ab.
endef

$(eval $(call BuildPackageGluon,$(PKG_NAME)))
