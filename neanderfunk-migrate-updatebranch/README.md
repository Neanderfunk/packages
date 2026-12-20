neanderfunk-migrate-updatebranch
=================================

Upgrade-Skript (`lib/gluon/upgrade/910-neanderfunk-migrate-updatebranch`,
läuft wie jedes Gluon-Upgrade-Skript bei jedem `gluon-reconfigure`, also
auch nach jedem sysupgrade), das Autoupdater-Branches aufräumt, die es in
aktuellen Site-Konfigurationen nicht mehr gibt.

Steht `autoupdater.settings.branch` eines Knotens noch auf einem der
veralteten Branches `experimental`, `broken`, `experimentall2tp`,
`stablel2tp` oder `beta`, wird er auf `stable` zurückgestellt. Danach werden
die uci-Sektionen `autoupdater.experimental`, `autoupdater.experimentall2tp`,
`autoupdater.stablel2tp` und `autoupdater.beta` gelöscht, egal auf welchem
Branch der Knoten landet; sonst blieben sie für immer als verwaiste
Konfiguration stehen, denn der Autoupdater selbst entfernt sie nie.
`autoupdater.broken` bleibt stehen.

Weil das Skript bei jedem Upgrade läuft, setzt es auch einen Knoten, der
gerade erst von Hand auf `broken` gestellt wurde, nach dem nächsten
sysupgrade wieder auf `stable`.

Für einen Knoten ohne eine dieser Branch-Einstellungen gibt es nichts zu
migrieren.

Feed einbinden wie im [Feed-README](../README.md#using-this-feed) beschrieben,
dann `neanderfunk-migrate-updatebranch` in `site.mk` oder
`image-customization.lua` eintragen.

Platzbedarf
-----------

Schätzung (22.11.2026, Build 26112210bro). Methode und alle Pakete im
Vergleich: [docs/platzbedarf.md](../docs/platzbedarf.md).

- **Flash:** unter 1 KB im squashfs (xz).
- **RAM, dauerhaft:** nichts.
- **RAM, kurzzeitig:** nur bei `gluon-reconfigure`, also beim ersten Boot nach einem Update (Upgrade-Skript).
