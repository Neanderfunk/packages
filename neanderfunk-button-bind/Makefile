include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-button-bind
PKG_VERSION:=1
PKG_RELEASE:=1

PKG_LICENSE:=MIT

PKG_BUILD_DIR := $(BUILD_DIR)/$(PKG_NAME)

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/$(PKG_NAME)
  TITLE:=Funktion der Taste waehlen
  DEPENDS:=+gluon-web-admin
  # Portiert von ffffm-button-bind (Freifunk Frankfurt am Main, MIT, siehe
  # LICENSE und README.md). Installiert dieselben Pfade und uebernimmt
  # denselben rfkill-Handler, die beiden duerfen nie in einem Image landen.
  CONFLICTS:=ffffm-button-bind
  MAINTAINER:=Freifunk im Neanderland <projekt@neanderfunk.de>
endef

define Package/$(PKG_NAME)/description
	Laesst Knotenbetreibende im Config-Mode waehlen, was die WLAN-Taste des
	Routers macht: WLAN an/aus, gar nichts (der Default), ein WLAN-Reset
	oder ein Nachtmodus, der die LEDs dunkel haelt und sie nur leuchten
	laesst, solange die Taste gedrueckt ist. Uebernimmt /etc/rc.button/rfkill
	und behaelt OpenWrts urspruenglichen Handler als rfkill.owrt fuer den
	Default-Fall.
endef

$(eval $(call BuildPackageGluon,$(PKG_NAME)))
