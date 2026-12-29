# SPDX-License-Identifier: BSD-3-Clause
# SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
include $(TOPDIR)/rules.mk

PKG_NAME:=neanderfunk-shoutbox
PKG_VERSION:=1
PKG_LICENSE:=BSD-3-Clause

include $(TOPDIR)/../package/gluon.mk
include ../neanderfunk.mk

define Package/neanderfunk-shoutbox
  TITLE:=Shoutbox auf dem Knoten, lokal und ueber MeshCore
  DEPENDS:=+gluon-core +gluon-status-page +uhttpd +ucode +ucode-mod-fs +ucode-mod-ubus +ucode-mod-uloop +ucode-mod-digest +ucode-mod-socket
  USERID:=shoutbox=818:shoutbox=818:dialout=20
  MAINTAINER:=Freifunk im Neanderland <projekt@neanderfunk.de>
endef

define Package/neanderfunk-shoutbox/conffiles
/etc/config/shoutbox
endef

define Package/neanderfunk-shoutbox/description
  Chat im Browser fuer das Freifunk-WLAN: ein Bereich auf diesem Knoten, einer
  fuer die ganze Freifunk-Domain. Mit einem MeshCore-Modul (USB-Companion) am
  Knoten kommen MeshCore-Kanaele dazu. Ab Werk aus. Den USB-Treiber dafuer
  (kmod-usb-acm und andere) bringt die Geraeteauswahl der Firmware mit.
endef

$(eval $(call BuildPackageGluon,neanderfunk-shoutbox))
