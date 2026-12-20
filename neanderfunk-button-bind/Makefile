include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-button-bind
PKG_VERSION:=1
PKG_RELEASE:=1

PKG_LICENSE:=MIT

PKG_BUILD_DIR := $(BUILD_DIR)/$(PKG_NAME)

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  TITLE:=Funktion für die WLAN-Taste
  DEPENDS:=+gluon-web-admin
  # Portiert aus ffffm-button-bind (Freifunk Frankfurt am Main, MIT, siehe
  # LICENSE und README.md). Installiert dieselben Pfade und uebernimmt denselben
  # rfkill-Handler, die beiden duerfen also nie in einem Image landen.
  CONFLICTS:=ffffm-button-bind
  MAINTAINER:=Freifunk im Neanderland <projekt@neanderfunk.de>
endef

define Package/$(PKG_NAME)/description
	Lässt die Betreibenden im Config-Mode wählen, was die WLAN-Taste des
	Routers tut: WLAN an/aus, gar nichts (die Vorgabe), ein WLAN-Reset oder ein
	Nachtmodus, der die LEDs dunkel hält und nur leuchten lässt, solange die
	Taste gedrückt ist. Übernimmt /etc/rc.button/rfkill und behält den
	ursprünglichen Handler von OpenWrt als rfkill.owrt für den Default-Fall.
endef

$(eval $(call BuildPackageGluon,$(PKG_NAME)))
