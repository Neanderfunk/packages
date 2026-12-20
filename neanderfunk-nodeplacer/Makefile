# SPDX-License-Identifier: BSD-2-Clause
# SPDX-FileCopyrightText: 2026 Neanderfunk / Eulenfunk
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-nodeplacer
PKG_VERSION:=0.1
PKG_RELEASE:=3
PKG_LICENSE:=BSD-2-Clause

PKG_BUILD_DIR := $(BUILD_DIR)/$(PKG_NAME)

include $(TOPDIR)/../package/gluon.mk
include $(INCLUDE_DIR)/cmake.mk

define Package/neanderfunk-nodeplacer
  TITLE:=Einzelne Knoten per signiertem Manifest in eine andere Domain verschieben
  DEPENDS:=+gluon-core +autoupdater +micrond +gluon-web-admin \
	+libgluonutil +libjson-c +libubox +libuclient +libuci +libecdsautil
  CONFLICTS:=gluon-hoodselector
  MAINTAINER:=Neanderfunk <technik@neanderfunk.de>
endef

define Package/neanderfunk-nodeplacer/description
	Knoten holen regelmaessig ein signiertes Manifest (gleiche Signier-Tools
	und Keys wie beim Autoupdater-Manifest) von den Servern der Community.
	Ein Knoten, der seine eigene Node-ID darin findet, wechselt in die
	verlangte Domain: entweder lokal (Multidomain-Firmware,
	gluon-switch-domain) oder, indem er ueber den normalen Autoupdater die
	Firmware der Ziel-Domain installiert. Fuegt der Config-Mode-Seite
	"Erweiterte Einstellungen" einen Tab hinzu, ueber den Knotenbetreibende
	widersprechen koennen (nodeplacer.settings.disable); mit
	nodeplacer.config_mode = false in der site.conf wird der Tab gar nicht
	registriert. Ohne nodeplacer-Block in der site.conf ist das Paket mit
	Defaults aktiv: Mirrors, Keys und Threshold des Autoupdater-Branches,
	auf dem der Knoten laeuft.
endef

define Package/neanderfunk-nodeplacer/conffiles
/etc/config/nodeplacer
endef

$(eval $(call BuildPackageGluon,neanderfunk-nodeplacer))
