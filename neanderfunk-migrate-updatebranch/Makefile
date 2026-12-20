include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-migrate-updatebranch
PKG_VERSION:=v2018.1
PKG_RELEASE:=5

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  TITLE:=Autoupdater-Branches und -Einstellungen migrieren
  DEPENDS:=+gluon-core
  CONFLICTS:=eulenfunk-migrate-updatebranch
endef

define Package/$(PKG_NAME)/description
	Setzt Autoupdater-Branches und -Einstellungen von veralteten Branches um.
endef

define Package/$(PKG_NAME)/install
	$(CP) ./files/* $(1)/
	$(call NfStripShell,$(1))
endef

$(eval $(call BuildPackageGluon,$(PKG_NAME)))
