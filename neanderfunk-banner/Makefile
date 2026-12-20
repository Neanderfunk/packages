include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-banner
PKG_VERSION:=4
PKG_RELEASE:=$(GLUON_VERSION).$(GLUON_SITE_CODE)-$(GLUON_RELEASE).$(GLUON_CONFIG_VERSION)

PKG_BUILD_DIR := $(BUILD_DIR)/$(PKG_NAME)

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  SECTION:=neanderfunk
  CATEGORY:=Customization
  TITLE:=Ersatz für die Banner-Datei
  DEPENDS:=+gluon-core +gluon-neighbour-info +busybox
  # ffmuc-custom-banner besitzt ebenfalls /etc/banner.gluon und ersetzt ebenfalls
  # das Login-Banner, nur erzeugt aus einem Upgrade-Skript statt per Symlink.
  # Beide zugleich installiert, ueberschrieben sich gegenseitig die Datei.
  CONFLICTS:=ffmuc-custom-banner gluon-banner neanderfunk-gluonbanner-tiny
  MAINTAINER:=Eulenfunk www.eulenfunk.de Andreas Dorfer
  URL:=https://github.com/Neanderfunk/packages
  SOURCE:=https://github.com/Neanderfunk/packages.git
endef

define Package/$(PKG_NAME)/description
	Sackgasse 2021.1 (OpenWrt 19.07, swconfig): Kern von neanderfunk-banner
	aus v2025.1.x. Ersetzt /etc/banner und /etc/profile (als umkehrbare
	Symlinks) durch ein Gluon-Login-Banner; das Profil führt das Profil von
	OpenWrt aus und danach, in interaktiven Shells, nodestatus: eine Übersicht
	in 80 Spalten über das, was wirklich läuft (Knoten, Firmware, Ports, VPN,
	Gateway, Clients, Radios mit Kanal und Sendeleistung live aus iwinfo und
	Mesh-Nachbarn), gefolgt von Warnungen. Befehle: nodestatus, nodeinfo,
	switch0/switchstatus, reconf, v4up, vpn, routername, kontakt, help.
	Ohne portrole, channel, offlinescan und flash (4/32-Flash).
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
endef

define Build/Configure
endef

define Build/Compile
	$(call GluonSrcDiet,./luasrc,$(PKG_BUILD_DIR)/luadest/)
endef

define Package/$(PKG_NAME)/preinst
#!/bin/sh
cd "$${IPKG_INSTROOT}/etc/"
# Die Originaldatei genau einmal sichern, fuer immer. Geschuetzt durch ein schon
# vorhandenes ".openwrt", damit eine Neuinstallation/ein Upgrade (banner/profile
# aus frueherer Installation schon unser Symlink) das nie wiederholt und die
# einzige echte Sicherung mit zufaellig gerade vorhandenem Inhalt ueberschreibt.
if [ ! -e "./banner.openwrt" ] && [ -f "./banner" ] && [ ! -h "./banner" ] ; then
	/bin/mv "./banner" "./banner.openwrt"
fi
if [ ! -e "./profile.openwrt" ] && [ -f "./profile" ] && [ ! -h "./profile" ] ; then
	/bin/mv "./profile" "./profile.openwrt"
fi
exit 0
endef

define Package/$(PKG_NAME)/postinst
#!/bin/sh
cd "$${IPKG_INSTROOT}/etc/"
/bin/rm -f "./banner"
/bin/ln -s "./banner.gluon" "./banner"
/bin/rm -f "./profile"
/bin/ln -s "./profile.gluon" "./profile"
exit $$?
endef

define Package/$(PKG_NAME)/prerm
#!/bin/sh
cd "$${IPKG_INSTROOT}/etc/"
if [ -h "./banner" ] ; then
	[[ "$$(readlink -n ./banner)" == "./banner.gluon" ]] && \
	/bin/rm -f "./banner" && \
	[ -f "./banner.openwrt" ] && \
	/bin/ln -s "./banner.openwrt" "./banner"
fi
if [ -h "./profile" ] ; then
	[[ "$$(readlink -n ./profile)" == "./profile.gluon" ]] && \
	/bin/rm -f "./profile" && \
	[ -f "./profile.openwrt" ] && \
	/bin/ln -s "./profile.openwrt" "./profile"
fi
exit 0
endef

define Package/$(PKG_NAME)/install
	$(INSTALL_DIR) $(1)/etc/
	$(INSTALL_DATA) ./files/etc/banner.gluon $(1)/etc/
	$(INSTALL_DATA) ./files/etc/profile.gluon $(1)/etc/
	$(CP) ./files/* $(1)/
	$(CP) $(PKG_BUILD_DIR)/luadest/* $(1)/
	$(call NfStripShell,$(1))
endef

$(eval $(call BuildPackage,$(PKG_NAME)))
