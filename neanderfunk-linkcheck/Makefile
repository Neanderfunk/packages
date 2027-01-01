include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-linkcheck
PKG_VERSION:=7

PKG_BUILD_DIR := $(BUILD_DIR)/$(PKG_NAME)

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  SECTION:=gluon
  CATEGORY:=Gluon
  TITLE:=Nachbar-Check fuer WLAN und batman
  DEPENDS:=+neanderfunk-common +gluon-core +micrond
endef

define Package/$(PKG_NAME)/description
	Ueberwacht alles am Netz rund um den Knoten: WLAN-/LAN-Mesh-Links,
	batman-Interfaces, Bridges und ihre Ports darauf, ob Nachbarn oder
	Mitglieder fehlen, die vorher zu sehen waren, dazu das batman-Gateway
	und die IPv6-Anycast-Adresse. Ein Link, der eine "Insel" bleibt,
	eskaliert von einem WLAN-Neustart zu einem Reboot; das holt abgestuerzte
	oder festgefahrene Treiber zurueck, die ein einfacher WLAN-Neustart nicht
	reparieren wuerde. Ein Check wird erst scharf, wenn er das Ding einmal
	funktionieren gesehen hat; ein Knoten, der zu Recht allein ist,
	eskaliert also nie. Ein verschwundener VPN-Uplink hat eigene Stufen
	(tunneldigger, WAN, Port, Reboot), ohne das WLAN anzufassen. Die genaue Trigger-Logik und ein Beispiel-Log stehen
	in README.md.
	Jeder Check laesst sich pro Knoten abschalten
	(uci set linkcheck.<check>.disabled=1), und die Reboot-Sperre nach dem
	Boot ist einstellbar (linkcheck.settings.reboot_uptime_min, Default 60
	Minuten); beides kann aus der site.conf vorbelegt werden. Der Name des
	Checks steht im geloggten Reboot-Grund und laesst sich so in
	`logread -f` ablesen. Siehe README.md.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
endef

define Build/Configure
endef

define Build/Compile
endef

# Glob statt Dateiliste: die common.sh fehlte in der Liste und ging mit 5,9 KB
# reinem Kommentar ungestrippt ins Image.
define Package/$(PKG_NAME)/install
	$(CP) ./files/* $(1)/
	$(call NfStripShell,$(1))
endef

$(eval $(call BuildPackage,$(PKG_NAME)))
