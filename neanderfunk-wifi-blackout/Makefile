include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-wifi-blackout
PKG_VERSION:=2

PKG_BUILD_DIR := $(BUILD_DIR)/$(PKG_NAME)

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  SECTION:=neanderfunk
  CATEGORY:=Workarounds
  TITLE:=Workaround für den WLAN-Blackout (Eulenfunk, FreifunkHochstift)
  DEPENDS:=+gluon-core +micrond
  CONFLICTS:=neanderfunk-ath9kblackout eulenfunk-ath9kblackout gluon-ath9kblackout
  MAINTAINER:=Freifunk im Neanderland <projekt@neanderfunk.de>
endef

define Package/$(PKG_NAME)/description
	Erkennt einen WLAN-Blackout (die Radios sind up, aber auf dem ganzen
	Knoten ist keine einzige Station verbunden, weder Client noch Mesh-Peer, und
	das schon seit Stunden) und startet das WLAN neu, mit Reboot, wenn das nicht
	hilft. Anders als die anderen Checks in diesem Feed hat es bewusst keine
	Regel "scharf erst, wenn der gesunde State gesehen wurde"; deshalb erwischt
	nur es ein Radio, das vom ersten Moment an kaputt ist. Nicht auf einen
	Chipsatz beschränkt. Je Knoten abschaltbar
	(uci set wifi_blackout.settings.disabled=1). Siehe README.md.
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
