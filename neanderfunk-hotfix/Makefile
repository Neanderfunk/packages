include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-hotfix
PKG_VERSION:=1

PKG_BUILD_DIR := $(BUILD_DIR)/$(PKG_NAME)

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  SECTION:=gluon
  CATEGORY:=Workaround
  TITLE:=Hotfix-Sammlung: WLAN neu initialisieren oder Reboot bei verschiedenen Fehlerzustaenden (Ruben Kelevra & Eulenfunk)
  DEPENDS:=+neanderfunk-common +gluon-core +micrond
  CONFLICTS:=ffac-mt7915-hotfix
endef

define Package/$(PKG_NAME)/description
	Micrond-Jobs, die Zustaende erkennen und umgehen, aus denen ein Knoten
	sonst nicht von selbst herauskaeme, alle zur Gesundheit dieses Geraets
	und nicht des Netzes drumherum: "deadly wounded"-Zustaende von batman-adv
	und Atheros-Treiber, zu viele verirrte tunneldigger-Instanzen,
	hostapd-Prozesse mit veralteten PID-Dateien, ein AP, dessen Clients alle
	verschwunden sind, br-client ohne Adresse aus dem Site-Praefix,
	verschwundenes respondd oder dropbear, Ethernet-TX haengt nach einem
	Transmit-Timeout (mtk_soc_eth, nur geloggt, solange nicht
	eingeschaltet), und ein Deadman-Watchdog fuer micrond selbst. Checks zum
	Netz (Gateway, Anycast, Mesh-Nachbarn, Bridge-Ports) liegen in
	neanderfunk-linkcheck. Jeder Check laesst sich pro Knoten abschalten
	(uci set hotfix.<check>.disabled=1), und die Reboot-Sperre nach dem
	Boot ist einstellbar (hotfix.settings.reboot_uptime_min, Default 60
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

# Ueber Globs statt ueber eine Dateiliste: die Liste war zuletzt unvollstaendig
# (common.sh, IfNoWificlient.sh und watchdog.sh gingen ungestrippt ins Image,
# allein die common.sh mit 7 KB reinem Kommentar), und eine Liste, die man beim
# Anlegen einer Datei von Hand nachziehen muss, wird wieder unvollstaendig.
define Package/$(PKG_NAME)/install
	$(CP) ./files/* $(1)/
	$(call NfStripShell,$(1))
endef

$(eval $(call BuildPackage,$(PKG_NAME)))
