include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-preserve-wifichannel
PKG_VERSION:=2

PKG_BUILD_DIR := $(BUILD_DIR)/$(PKG_NAME)

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  SECTION:=admin
  CATEGORY:=Workaround
  DEPENDS:=+gluon-core
  CONFLICTS:=ffffm-keep-radio-channel
  TITLE:=WLAN-Kanäle über Updates halten, nach einem Wechsel von Site oder Domain einmal neu setzen
endef

define Package/$(PKG_NAME)/description
  Gluon setzt Kanal, Kanalliste und Breite bei jedem Update auf die Werte
  der Site zurück, außer der Schalter preserve_channels ist gesetzt (in Gluon
  2021.1 gluon-core.@wireless[0].preserve_channels). Gluon liest
  "wifi24.preserve_channels" nicht aus der site.conf; dieses Paket macht den
  Schlüssel zur Vorgabe für den Schalter:
  - Schalter wurde am Knoten noch nie aus der Site gesetzt: aus der Site
    setzen (bei einer Neuinstallation erst nach der ersten Konfiguration, damit
    der Wizard des Config-Mode seinen Outdoor-Schritt noch zeigt und eine dort
    gewählte Domain ihre Kanäle bekommt)
  - schon einmal gesetzt: bleibt, wie er ist, auch absichtlich entfernt
  - Site oder Domain gewechselt (nodeplacer, gluon-switch-domain): Die Kanäle
    der Site werden einmal angewendet, der Schalter bleibt, wie er ist
  - Outdoor-Mode (oder eine Outdoor-Kanalbreite) geändert: Die 5-GHz-Kanäle
    werden einmal angewendet, die anderen Bänder und der Schalter bleiben
  - je Band, zusätzlich zum globalen Schalter: gluon.wireless.
    preserve_channels_2g / _5g halten Kanal, Kanalliste und Breite nur dieses
    Bandes (in v2025.1.x setzt sie der Befehl "channel" von
    neanderfunk-banner; den gibt es in der Sackgasse nicht)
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
