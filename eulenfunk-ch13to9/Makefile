include $(TOPDIR)/rules.mk

PKG_NAME:=eulenfunk-ch13to9
PKG_VERSION:=1

PKG_BUILD_DIR := $(BUILD_DIR)/$(PKG_NAME)

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  SECTION:=admin
  CATEGORY:=Workaround
  DEPENDS:=+wireless-tools
  TITLE:=schiebt 2.4-GHz-Kanal 13 einmalig auf Kanal 9
endef

define Package/$(PKG_NAME)/description
  Manche Clients (Apple, Microsoft) verbinden sich schlecht mit APs auf
  2.4-GHz-Kanal 13. Solche Knoten werden auf Kanal 9 geschoben, auch wenn
  keepradiochannels gesetzt ist.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
endef

define Build/Configure
endef

define Build/Compile
endef

define Package/$(PKG_NAME)/install
	$(CP) ./files/* $(1)/
	$(call NfStripShell,$(1))
endef

$(eval $(call BuildPackage,$(PKG_NAME)))
