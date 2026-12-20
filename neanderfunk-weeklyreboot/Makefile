include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-weeklyreboot
PKG_VERSION:=2

PKG_BUILD_DIR := $(BUILD_DIR)/$(PKG_NAME)

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  SECTION:=gluon
  CATEGORY:=Gluon
  TITLE:=Woechentlicher Reboot, donnerstags
  DEPENDS:=+neanderfunk-common +gluon-core +micrond
  # ffac-weeklyreboot installiert dieselben zwei Pfade (den Worker und den
  # micron.d-Eintrag) und macht dieselbe Arbeit; gluon-weeklyreboot hiess
  # dieses Paket vor der Umbenennung und gibt es upstream noch. Jedes davon
  # zusammen mit diesem Paket heisst zwei woechentliche Reboots, die um
  # dieselben Dateien streiten.
  CONFLICTS:=ffac-weeklyreboot gluon-weeklyreboot
endef

define Package/$(PKG_NAME)/description
	Rebootet den Knoten einmal pro Woche, Donnerstag frueh zwischen 3:15 und
	6:00 zu einer zufaelligen Zeit, um lang laufende Speicher- und
	Zustandsprobleme zu beseitigen, bevor sie zum Problem werden. Laesst den
	Reboot aus, wenn der Autoupdater gerade laeuft. Der Zeitplan ist fest
	(files/usr/lib/micron.d/weeklyreboot), nicht ueber die site.conf
	einstellbar.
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
