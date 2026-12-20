include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-txpowerfix
PKG_VERSION:=4

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  TITLE:=Country und htmode aus den Kanälen, keine festgepinnte txpower
  DEPENDS:=+gluon-core
  CONFLICTS:=gluon-txpowerfix
endef

define Package/$(PKG_NAME)/description
  Setzt je Radio ein Country, abgeleitet aus den eingestellten Kanälen
  (DE/JP/TW/US), und den breitesten HT-Mode, den die Hardware bietet.
  Entfernt festgepinnte txpower-Werte einmal je Knoten und setzt nie einen.
  Port von neanderfunk-txpowerfix aus v2025.1.x.
endef

$(eval $(call BuildPackageGluon,$(PKG_NAME)))
