include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-weeklyreboot
PKG_VERSION:=2

PKG_BUILD_DIR := $(BUILD_DIR)/$(PKG_NAME)

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  SECTION:=gluon
  CATEGORY:=Gluon
  TITLE:=wöchentlicher Reboot donnerstags
  DEPENDS:=+neanderfunk-common +gluon-core +micrond
  # ffac-weeklyreboot installiert dieselben zwei Pfade (das Skript und den
  # micron.d-Eintrag) und tut dasselbe; gluon-weeklyreboot ist der fruehere Name
  # dieses Pakets und existiert upstream noch. Eins davon zusammen mit diesem
  # heisst zwei Wochen-Reboots, die sich um dieselben Dateien streiten.
  CONFLICTS:=ffac-weeklyreboot gluon-weeklyreboot
endef

define Package/$(PKG_NAME)/description
	Rebootet den Knoten einmal pro Woche, donnerstags früh zu einer
	zufälligen Zeit zwischen 3:15 und 6:00, um lang laufende Speicher- und
	State-Probleme abzuräumen, bevor sie zum Problem werden. Fällt aus, wenn der
	Autoupdater gerade läuft. Der Zeitplan steht fest
	(files/usr/lib/micron.d/weeklyreboot) und ist nicht über die site.conf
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
