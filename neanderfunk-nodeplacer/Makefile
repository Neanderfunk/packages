# SPDX-License-Identifier: BSD-2-Clause
# SPDX-FileCopyrightText: 2026 Neanderfunk / Eulenfunk
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-nodeplacer
PKG_VERSION:=0.1
PKG_RELEASE:=1
PKG_LICENSE:=BSD-2-Clause

PKG_BUILD_DIR := $(BUILD_DIR)/$(PKG_NAME)

include $(TOPDIR)/../package/gluon.mk
include $(INCLUDE_DIR)/cmake.mk

define Package/neanderfunk-nodeplacer
  TITLE:=Einzelne Knoten in eine andere Domain verschieben, gesteuert über ein signiertes Manifest
  DEPENDS:=+gluon-core +autoupdater +micrond +gluon-web-admin \
	+libgluonutil +libjson-c +libubox +libuclient +libuci +libecdsautil +luabitop
  CONFLICTS:=gluon-hoodselector
  MAINTAINER:=Neanderfunk <technik@neanderfunk.de>
endef

define Package/neanderfunk-nodeplacer/description
	Die Knoten holen regelmäßig ein signiertes Manifest (dieselben
	Signier-Tools und Keys wie beim Autoupdater-Manifest) von den Servern der
	Community. Ein Knoten, der seine eigene Node-ID darin findet, wechselt in
	die angeforderte Domain: entweder lokal (Multi-Domain-Firmware,
	gluon-switch-domain) oder, indem er die Firmware der Ziel-Domain über den
	regulären Autoupdater installiert. Fügt der Seite "Erweiterte
	Einstellungen" im Config-Mode einen Tab hinzu, über den Betreibende
	widersprechen können (nodeplacer.settings.disable); mit
	nodeplacer.config_mode = false in der site.conf wird der Tab gar nicht
	erst angelegt. Ohne nodeplacer-Block in der site.conf ist das Paket mit
	Vorgaben aktiv: Mirrors, Keys und Threshold des Autoupdater-Branches, auf
	dem der Knoten läuft.
endef

define Package/neanderfunk-nodeplacer/conffiles
/etc/config/nodeplacer
endef

$(eval $(call BuildPackageGluon,neanderfunk-nodeplacer))
