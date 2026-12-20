gluon wifi neighbour check
==========================

Altpaket aus dem Eulenfunk-Feed (2016), das keine Site der Sackgasse baut.
Laut seiner ursprünglichen Beschreibung setzt es IBSS/Ad-hoc voraus und passt
nicht zu 802.11s-Mesh. Den Fall deckt neanderfunk-linkcheck ab
(`mesh_neighbours`).

Das Skript schaut nach WLAN-Mesh-Nachbarn. Werden (nach dem Boot) einmal
mindestens 2 Mesh-Nachbarn gefunden, geht das Skript in den Trigger-Mode.

Danach schlägt das Fehlen von Nachbarn im WLAN-Mesh Alarm. Fehlen sie in der
nächsten Minute immer noch, rebootet der Knoten.

### So kommt das Modul in die eigene Firmware

Im Verzeichnis `./gluon/site/` eine Datei `modules` mit diesem Inhalt
anlegen:

```
GLUON_SITE_FEEDS="eulenfunk"
PACKAGES_EULENFUNK_REPO=https://github.com/eulenfunk/packages.git
# add the latest commit ID of this repository here
PACKAGES_EULENFUNK_COMMIT=1951b97db14ca7b098db76cd6c64363a14de3903
PACKAGES_EULENFUNK_BRANCH=chaos-calmer
```

Danach lässt sich das Paket `gluon-wificheck` in der site.mk eintragen.

Dieser Branch des Skripts enthält die Fassung für den Gluon-Branch
`v2016.1.x` auf Basis von OpenWrt chaos-calmer, sollte aber auch mit 2018.1.x
laufen (ungetestet).
