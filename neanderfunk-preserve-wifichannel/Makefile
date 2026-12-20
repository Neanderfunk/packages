include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-preserve-wifichannel
PKG_VERSION:=4

PKG_BUILD_DIR := $(BUILD_DIR)/$(PKG_NAME)

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  SECTION:=admin
  CATEGORY:=Workaround
  DEPENDS:=+gluon-core
  TITLE:=WLAN-Kanaele ueber Updates behalten, nach einem Site-/Domainwechsel einmal neu setzen
endef

define Package/$(PKG_NAME)/description
  Gluon setzt Kanal, Kanalliste und Breite bei jedem Update auf die Werte
  der Site zurueck, ausser die uci-Option gluon.wireless.preserve_channels ist
  gesetzt. Gluon liest "wifi24.preserve_channels" nicht aus der site.conf;
  dieses Paket macht diesen Key zum Default der uci-Option:
  - Key fehlt auf einem Knoten: aus der Site setzen (bei einer
    Neuinstallation erst nach der Ersteinrichtung, damit der Wizard im
    Config-Mode seinen Outdoor-Schritt noch zeigt und eine dort gewaehlte
    Domain ihre Kanaele bekommt)
  - Key vorhanden (0 oder 1): bleibt unberuehrt
  - Site oder Domain gewechselt (nodeplacer, gluon-switch-domain): Die
    Kanaele der Site werden einmal gesetzt, gluon.wireless.preserve_channels
    bleibt, wie es ist
  - Outdoor-Modus (oder eine Outdoor-Kanalbreite) geaendert: Die
    5-GHz-Kanaele werden einmal gesetzt, die anderen Baender und
    gluon.wireless.preserve_channels bleiben
  - pro Band, zusaetzlich zum globalen Schalter: gluon.wireless.
    preserve_channels_2g / _5g behalten Kanal, Kanalliste und Breite nur
    dieses Bandes (gesetzt vom Befehl "channel" aus neanderfunk-banner)
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
endef

define Build/Configure
endef

define Build/Compile
	$(call GluonSrcDiet,./luasrc,$(PKG_BUILD_DIR)/luadest/)
endef

define Package/$(PKG_NAME)/install
	$(CP) $(PKG_BUILD_DIR)/luadest/* $(1)/
	$(call NfStripShell,$(1))
endef

define Package/$(PKG_NAME)/postinst
#!/bin/sh
$(call GluonCheckSite,check_site.lua)
endef

$(eval $(call BuildPackage,$(PKG_NAME)))
