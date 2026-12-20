include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-txpowerfix
PKG_VERSION:=1

PKG_BUILD_DIR := $(BUILD_DIR)/$(PKG_NAME)

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  SECTION:=admin
  CATEGORY:=Workaround
  DEPENDS:=+gluon-core +libiwinfo-lua
  TITLE:=Regulatorisches Land und breitester HT-Modus pro Radio, keine feste Sendeleistung
endef

define Package/$(PKG_NAME)/description
  Leitet aus den eingestellten Kanaelen ein regulatorisches Land
  (DE/JP/TW/US) ab und setzt pro Radio den breitesten HT-Modus, den die
  Hardware bietet. Laeuft als normales Upgrade-Skript von
  gluon-reconfigure, auch bei dem, das "Speichern & Neustarten" im
  Config-Mode ausloest, und schreibt nur Config: kein WLAN-Neustart, kein
  iwinfo-Befehl, kein sleep, uhttpd killt das CGI des Config-Mode nach
  60 s.
  Es setzt keine feste txpower mehr und entfernt vorhandene einmal pro
  Knoten (in sysconfig vermerkt, spaetere Werte bleiben unberuehrt): Ohne
  festen Wert nutzt der Kernel schon min(Hardware, regulatorisches Limit)
  fuer den aktuellen Kanal. Um eine vor dieser einmaligen Bereinigung
  gesetzte txpower zu behalten:
    uci set gluon.wireless.preserve_txpower='1'
  Mit gesetztem gluon.wireless.preserve_channels bleibt htmode unberuehrt.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
endef

define Build/Configure
endef

# Die Datei ist Lua (#!/usr/bin/lua), nicht Shell. Sie lag unter files/ und
# wurde mit gluonShellDiet.sh behandelt - einem sed, das Zeilen mit '#'
# entfernt. Lua kommentiert mit '--', der Aufruf entfernte also exakt null
# Zeilen. Jetzt liegt sie unter luasrc/ und geht durch Gluons eigenen
# Lua-Minifier, so wie es neanderfunk-wifi-blackout im selben Feed macht.
define Build/Compile
	$(call GluonSrcDiet,./luasrc,$(PKG_BUILD_DIR)/luadest/)
endef

define Package/$(PKG_NAME)/install
	$(CP) $(PKG_BUILD_DIR)/luadest/* $(1)/
	$(call NfStripShell,$(1))
endef

$(eval $(call BuildPackage,$(PKG_NAME)))
