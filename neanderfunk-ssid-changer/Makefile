include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-ssid-changer
PKG_VERSION:=8

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  TITLE:=schaltet die SSID auf eine Offline-SSID, damit Clients sich nicht mit einem WLAN ohne Netz verbinden
  DEPENDS:=+gluon-web-admin +micrond
  CONFLICTS:=gluon-ssid-changer
endef

define Package/$(PKG_NAME)/description
  Skript, das die SSID auf eine Offline-SSID umschaltet, wenn keine
  Verbindung zu einem Gateway besteht. Diese SSID lässt sich aus dem
  Hostnamen des Knotens (erster und letzter Teil des Namens) oder der
  MAC-Adresse bilden, damit Beobachtende erkennen, welcher Knoten ausgefallen
  ist. micrond ruft das Skript einmal pro Minute auf, und es schaltet höchstens
  einmal je einstellbarem Zeitraum von online auf die Offline-SSID.
endef


define Build/Compile
	$(call Gluon/Build/Compile)
	$(CP) shsrc/ssid-changer.sh $(PKG_BUILD_DIR)/ssid-changer.sh
endef

define Package/$(PKG_NAME)/install
	$(Gluon/Build/Install)

	$(INSTALL_DIR) $(1)/lib/gluon/ssid-changer
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/ssid-changer.sh $(1)/lib/gluon/ssid-changer/
	$(call NfStripShell,$(1))
endef


$(eval $(call BuildPackageGluon,$(PKG_NAME)))
