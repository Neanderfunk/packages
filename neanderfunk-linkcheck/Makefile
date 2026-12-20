include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-linkcheck
PKG_VERSION:=3

PKG_BUILD_DIR := $(BUILD_DIR)/$(PKG_NAME)

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  SECTION:=gluon
  CATEGORY:=Gluon
  TITLE:=Nachbarcheck für WLAN und batman
  DEPENDS:=+neanderfunk-common +gluon-core +micrond
  CONFLICTS:=gluon-linkcheck
endef

define Package/$(PKG_NAME)/description
	Überwacht alles am Netz um den Knoten: WLAN/LAN-Mesh-Links,
	batman-Interfaces, Bridges und ihre Ports darauf, ob Nachbarn oder Mitglieder
	verschwinden, nachdem sie schon gesehen wurden, dazu das batman-Gateway und
	die IPv6-Anycast-Adresse. Ein Link, der eine "Insel" bleibt, eskaliert von
	einem WLAN-Restart zum Reboot; das holt abgestürzte oder festgefahrene
	Treiber zurück, die ein bloßer WLAN-Restart nicht repariert. Ein Check wird
	erst scharf, wenn er das Überwachte einmal funktionieren gesehen hat, ein
	berechtigt allein stehender Knoten eskaliert also nie. Die genaue
	Trigger-Logik und ein Beispiel-Log stehen in README.md.
	Jeder Check lässt sich je Knoten abschalten (uci set
	linkcheck.<check>.disabled=1), und der Reboot-Hold-off nach dem Boot ist
	einstellbar (linkcheck.settings.reboot_uptime_min, Vorgabe 60 Minuten);
	beides lässt sich aus der site.conf vorgeben. Der Name des Checks steht im
	geloggten Reboot-Grund, man kann ihn also in `logread -f` ablesen. Siehe
	README.md.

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
