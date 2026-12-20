neanderfunk-migrate-updatebranch
================================

Stellt Knoten von veralteten Autoupdater-Branches und von `broken` auf
`stable` zurück und löscht die uci-Sektionen der nicht
mehr gebauten Branches. Läuft als Upgrade-Skript
`/lib/gluon/upgrade/910-neanderfunk-migrate-updatebranch` bei jedem
`gluon-reconfigure`, also auch nach jedem sysupgrade.

Steht `autoupdater.settings.branch` eines Knotens noch auf einem der
Branches `experimental`, `broken`, `experimentall2tp`, `stablel2tp` oder
`beta`, wird er auf `stable` zurückgestellt. Danach werden
die uci-Sektionen `autoupdater.experimental`, `autoupdater.experimentall2tp`,
`autoupdater.stablel2tp` und `autoupdater.beta` gelöscht, egal auf welchem
Branch der Knoten landet; sonst blieben sie für immer als verwaiste
Konfiguration stehen, denn der Autoupdater selbst entfernt sie nie.
`autoupdater.broken` bleibt stehen.

`broken` ist kein veralteter Branch: Er wird weiter gebaut, seine Sektion
bleibt. Ein Knoten, der von Hand auf `broken` gestellt wird, fällt aber beim
nächsten Upgrade wieder auf `stable` zurück, weil das Skript bei jedem Upgrade
läuft.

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
