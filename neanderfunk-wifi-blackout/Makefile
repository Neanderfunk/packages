include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-wifi-blackout
PKG_VERSION:=2

PKG_BUILD_DIR := $(BUILD_DIR)/$(PKG_NAME)

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  SECTION:=neanderfunk
  CATEGORY:=Workarounds
  TITLE:=Workaround fuer WLAN-Blackouts (Eulenfunk, FreifunkHochstift)
  DEPENDS:=+neanderfunk-common +gluon-core +micrond
  CONFLICTS:=neanderfunk-ath9kblackout eulenfunk-ath9kblackout gluon-ath9kblackout
  MAINTAINER:=Freifunk im Neanderland <projekt@neanderfunk.de>
endef

define Package/$(PKG_NAME)/description
	Erkennt einen WLAN-Blackout (die Radios sind an, aber nirgends auf dem
	Knoten ist eine einzige Station assoziiert, weder Client noch
	Mesh-Peer, und das seit Stunden) und startet das WLAN neu, und rebootet,
	wenn das nicht hilft. Anders als die anderen Checks in diesem Feed hat
	er absichtlich keine Regel "erst scharf, wenn der gesunde Zustand gesehen
	wurde"; deshalb ist er der einzige, der ein Radio erwischt, das von
	Anfang an kaputt ist. Auf keinen Chipsatz beschraenkt. Pro Knoten
	abschaltbar (uci set wifi_blackout.settings.disabled=1). Siehe
	README.md.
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
	$(CP) ./files/* $(1)/
	$(CP) $(PKG_BUILD_DIR)/luadest/* $(1)/
	$(call NfStripShell,$(1))
endef

define Package/$(PKG_NAME)/postinst
#!/bin/sh
$(call GluonCheckSite,check_site.lua)
endef

$(eval $(call BuildPackage,$(PKG_NAME)))
