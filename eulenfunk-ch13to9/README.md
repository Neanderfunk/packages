eulenfunk-ch13to9
=================

Das Paket schiebt Knoten beim ersten Upgrade von Kanal 13 auf Kanal 9, auch
wenn per UCI "keep wifi channel" eingeschaltet ist.

Hintergrund: Manche Clients (Apple) verbinden sich nicht mit Kanal 13,
bestehende Knoten mussten also umziehen. Das passiert genau einmal.

Bewusst geht es nicht auf den Kanal aus der site.conf, sondern fest auf 9.
Das über die neue site.conf einstellbar zu machen, wäre eine Verbesserung.

Derzeit steht es in keiner Site der Sackgasse, nur in einer alten
Test-Vorlage.

So kommt das Skript in die eigene Firmware:

```
GLUON_SITE_FEEDS="eulenfunk"
PACKAGES_EULENFUNK_REPO=https://github.com/eulenfunk/packages.git
PACKAGES_EULENFUNK_COMMIT=*/missing/*
PACKAGES_EULENFUNK_BRANCH=v2020.1.x
```

Danach lässt sich das Paket `eulenfunk-ch13to9` in der `site.mk` eintragen.
