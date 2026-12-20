# SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
# SPDX-License-Identifier: BSD-3-Clause
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-respondd
PKG_VERSION:=1
PKG_LICENSE:=BSD-3-Clause

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  TITLE:=respondd-Modul: Hardware, Radios, Offline-SSID, Ethernet-Links, Speicherdruck, Temperaturen
  DEPENDS:=+gluon-respondd +libiwinfo +libjson-c +libnl-tiny
endef

define Package/$(PKG_NAME)/description
  Ergänzt in respondd "neanderfunk" in nodeinfo (CPU-Modell, Flash-Größe,
  BIOS, preserve_channels) und statistics (je Radio Kanal live, HT-Mode, SSID,
  Sendeleistung, Country und Mesh-State; die Zähler der Offline-SSID von
  neanderfunk-ssid-changer; Link, Geschwindigkeit, Duplex und ein Hinweis auf
  ein beschädigtes Kabel je Ethernet-Port; Speicherdruck: MemAvailable,
  Refaults des Page Cache, Forks und zram, 60 s gecacht; Temperaturen von SoC
  und WLAN-Chip, wo die Hardware Sensoren hat, 10 s gecacht). In C
  geschrieben, damit es billig bleibt: Die Statusseite fragt statistics alle
  3 Sekunden ab.
endef

$(eval $(call BuildPackageGluon,$(PKG_NAME)))
