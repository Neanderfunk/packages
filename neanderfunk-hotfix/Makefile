include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-hotfix
PKG_VERSION:=1

PKG_BUILD_DIR := $(BUILD_DIR)/$(PKG_NAME)

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  SECTION:=gluon
  CATEGORY:=Workaround
  TITLE:=Hotfix-Sammlung: WLAN neu aufsetzen oder Reboot bei verschiedenen Fehlerzuständen (Ruben Kelevra & Eulenfunk)
  DEPENDS:=+neanderfunk-common +gluon-core +micrond
  CONFLICTS:=ffac-mt7915-hotfix eulenfunk-hotfix
endef

define Package/$(PKG_NAME)/description
	Micrond-Jobs, die Zustände erkennen und umgehen, aus denen ein Knoten
	sonst nicht von selbst herauskommt, alle zum Zustand dieses Geräts, nicht
	zum Netz drumherum: tödlich verletzte Zustände von batman-adv und
	atheros-Treiber, zu viele verirrte tunneldigger-Instanzen, AP-Interfaces,
	die hostapd nicht bedient, ein AP, dessen Clients alle verschwunden sind,
	br-client ohne Adresse aus dem Prefix der Site, respondd oder dropbear weg,
	ath10k hängt, Remote-Syslog-Socket mit veralteter Absenderadresse, und ein
	Deadman-Watchdog für micrond selbst. Checks zum Netz (Gateway, Anycast,
	Mesh-Nachbarn, Bridge-Ports) liegen in neanderfunk-linkcheck.
	Jeder Check lässt sich je Knoten abschalten (uci set
	hotfix.<check>.disabled=1), und der Reboot-Hold-off nach dem Boot ist
	einstellbar (hotfix.settings.reboot_uptime_min, Vorgabe 60 Minuten); beides
	lässt sich aus der site.conf vorgeben. Der Name des Checks steht im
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

# Ueber Globs statt ueber eine Dateiliste: die Liste war zuletzt unvollstaendig
# (common.sh, IfNoWificlient.sh und watchdog.sh gingen ungestrippt ins Image,
# allein die common.sh mit 7 KB reinem Kommentar), und eine Liste, die man beim
# Anlegen einer Datei von Hand nachziehen muss, wird wieder unvollstaendig.
define Package/$(PKG_NAME)/install
	$(CP) ./files/* $(1)/
	$(call NfStripShell,$(1))
endef

$(eval $(call BuildPackage,$(PKG_NAME)))
