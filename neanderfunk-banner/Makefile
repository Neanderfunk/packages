include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-banner
PKG_VERSION:=5
PKG_RELEASE:=11

PKG_BUILD_DIR := $(BUILD_DIR)/$(PKG_NAME)

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  SECTION:=neanderfunk
  CATEGORY:=Customization
  TITLE:=Ersatz fuer die Banner-Datei
  DEPENDS:=+gluon-core +gluon-neighbour-info +busybox
  # ffmuc-custom-banner besitzt ebenfalls /etc/banner.gluon und ersetzt auch
  # das Login-Banner, nur per Template aus einem Upgrade-Skript statt per
  # Symlink. Beide zugleich installiert ueberschreiben sich gegenseitig die
  # Datei.
  CONFLICTS:=ffmuc-custom-banner
  MAINTAINER:=Eulenfunk www.eulenfunk.de Andreas Dorfer
  URL:=https://github.com/Neanderfunk/packages
  SOURCE:=https://github.com/Neanderfunk/packages.git
endef

define Package/$(PKG_NAME)/description
	Ersetzt /etc/banner und /etc/profile (als umkehrbare Symlinks, beim
	Entfernen wiederhergestellt) durch ein Gluon-Login-Banner. Das Profile
	fuehrt zuerst OpenWrts eigenes Profile aus und dann, nur in interaktiven
	Shells, nodestatus: eine 80-spaltige Uebersicht dessen, was tatsaechlich
	laeuft (Knoten, Firmware, Ports, VPN, Gateway, Clients, Radios mit
	aktuellem Kanal, Breite, Modus und Sendeleistung, Mesh-Nachbarn),
	danach Warnungen. Installiert ausserdem Admin-Befehle: nodestatus,
	nodeinfo (Details), switch0/switchstatus (Port-Tabelle, auch bei DSA),
	portrole (Gluon-Rolle eines Interface anzeigen oder setzen, auch fuer
	zusaetzliche Ports wie eth2), reconf (gluon-reconfigure und Reboot im
	Hintergrund), v4up (IPv4 ueber das Mesh, verweigert, wenn der Uplink
	IPv4 hat), vpn (Mesh-VPN anzeigen oder dauerhaft ein-/ausschalten),
	routername/nodename (Knotenname anzeigen oder setzen), kontakt/contact
	(Kontaktadresse des Betreibers anzeigen oder setzen), domainswitch
	(Domains auflisten oder per Code, Nummer, Kurz- oder Langname mit
	Rueckfrage auf eine wechseln), flash (Firmware-Image per URL laden oder
	in einer Verzeichnis-URL finden, pruefen, bei wenig RAM Dienste wie den
	Autoupdater anhalten, sysupgrade; in interaktiven Shells macht
	"sysupgrade <url>" dasselbe), help.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
endef

define Build/Configure
endef

# Build/Compile bleibt Gluons Vorgabe (gluon.mk): Die Lua-Befehle liegen unter
# luasrc/ und werden mit luasrcdiet gekuerzt (ohne Kommentare ins Image), die
# Shell-Befehle unter files/ kuerzt NfStripShell.

# Sicherung und Symlinks stehen beide im postinst: Der Image-Bau mit apk (ab
# OpenWrt 25.12) fuehrt nur post-install-Skripte aus, ein preinst liefe nie.
define Package/$(PKG_NAME)/postinst
#!/bin/sh
cd "$${IPKG_INSTROOT}/etc/"
# Die Originaldatei genau einmal sichern, fuer immer. Geschuetzt dadurch, dass
# ".openwrt" schon existiert: So kann eine Neuinstallation oder ein Upgrade
# (banner/profile schon unser Symlink aus einer frueheren Installation) das
# hier nie erneut ausfuehren und die eine echte Sicherung mit zufaelligem
# Inhalt ueberschreiben.
if [ ! -e "./banner.openwrt" ] && [ -f "./banner" ] && [ ! -h "./banner" ] ; then
	/bin/mv "./banner" "./banner.openwrt"
fi
if [ ! -e "./profile.openwrt" ] && [ -f "./profile" ] && [ ! -h "./profile" ] ; then
	/bin/mv "./profile" "./profile.openwrt"
fi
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
	$(CP) $(PKG_BUILD_DIR)/luadest/. $(1)/
	$(call NfStripShell,$(1))
endef

$(eval $(call BuildPackage,$(PKG_NAME)))
