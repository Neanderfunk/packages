# SPDX-FileCopyrightText: 2023 Malte Möller, Jens Viisauksena, Ruben Barkow, Andreas Ziegler, Sven Eckelmann, Andreas Dorfer and Florian Maurer
# SPDX-License-Identifier: BSD-2-Clause
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-ssid-changer
PKG_VERSION:=5
PKG_RELEASE:=2

PKG_LICENSE:=BSD-2-Clause

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  TITLE:=Wechselt auf eine Offline-SSID, damit sich Clients nicht mit einem WLAN ohne Internet verbinden
  DEPENDS:=+neanderfunk-common +gluon-web-admin +gluon-state-check +micrond
  # Das ist ein Fork von ffac-ssid-changer und installiert genau dieselben
  # sechs Pfade (/etc/config/ssid-changer, den micron.d-Eintrag, das
  # Upgrade-Skript, den Worker und beide Config-Mode-Dateien), teilt dessen
  # State-Dateien in /tmp und stritte um dieselbe SSID. gluon-ssid-changer
  # ist die aeltere Shell-Variante, die dieser Feed frueher hatte, wieder mit
  # denselben Pfaden. Jedes davon zusammen mit diesem Paket ist ein Fehler,
  # also soll das der Paketmanager sagen, statt sich darauf zu verlassen,
  # dass es jemand weiss, der image-customization.lua bearbeitet.
  CONFLICTS:=ffac-ssid-changer gluon-ssid-changer
endef

define Package/$(PKG_NAME)/description
  Skript, das die SSID auf eine Offline-SSID umstellt, wenn keine
  Verbindung zu einem Gateway besteht. Diese SSID kann aus dem Hostnamen
  des Knotens erzeugt werden, mit erstem und letztem Teil des Knotennamens
  oder der MAC-Adresse, damit man erkennt, welcher Knoten ausgefallen ist.
  Das Skript wird von micrond einmal pro Minute aufgerufen und wechselt
  hoechstens einmal pro einstellbarem Zeitfenster von online auf die
  Offline-SSID.
endef

$(eval $(call BuildPackageGluon,$(PKG_NAME)))
