neanderfunk-migrate-updatebranch
================================

Einmaliges Upgrade-Skript
(`lib/gluon/upgrade/910-neanderfunk-migrate-updatebranch`, läuft wie jedes
andere Gluon-Upgrade-Skript beim sysupgrade), das Autoupdater-Branches
aufräumt, die es in den aktuellen Site-Konfigurationen nicht mehr gibt.

Diese Fassung ist für die Sackgasse: In v2025.1.x gehen alte Branches auf
`stable`, hier geht alles auf `sackgasse`, weil die 4/32-Geräte kein neueres
Release haben. Steht `autoupdater.settings.branch` eines Knotens auf
`experimental`, `broken`, `experimentall2tp`, `stablel2tp`, `beta` oder
`stable`, wird er auf `sackgasse` gesetzt.

Danach wird jede Sektion vom Typ `branch` gelöscht, deren Schlüssel nicht in
`site.autoupdater.branches` steht (nach dem Umsetzen, vor dem Sicherheitsnetz
unten; Vorschlag des Buildsystems, 04.10.2026). Sie blieben sonst für immer
als verwaiste Konfiguration liegen, denn der Autoupdater selbst entfernt sie
nie: `500-autoupdater` schreibt nur die Site-Schlüssel neu und lässt fremde
Sektionen stehen. Im Feld hatten Knoten noch `stable` mit den Mirrors der
großen Geräte. Übersprungen, wenn sich die Site-Schlüssel nicht lesen lassen.

**Sicherheitsnetz (04.10.2026):** `autoupdater.settings.branch` nennt die
*Sektion* des Branches (den Site-Schlüssel), nicht ihren `name`. Gibt es
diese Sektion nicht, bricht der Autoupdater ab ("unable to load branch
configuration"), und der Knoten bekommt nie wieder ein Update. Gesehen am
Testknoten: Die Site hat `stable = { name = 'sackgasse' }`, die alten
Feld-Images hatten den Schlüssel `sackgasse`, und `settings.branch='sackgasse'`
überstand das Update. Das Skript nimmt dann die Sektion, deren `name` passt,
sonst den Default der Site.

Getestet auf dem WR841N v9 mit dem Fall aus dem Feld (Sektionen stable,
broken, sackgasse, beta; settings.branch=sackgasse) als uci-Deltas, danach
zurückgenommen.

Das betrifft nur Knoten, die von einer Firmware kommen, die alt genug ist, um
noch eine dieser Branch-Einstellungen zu tragen; auf einer sauberen,
aktuellen Installation gibt es nichts zu migrieren.

Den Feed in der Datei `modules` der Site eintragen (neben `site.conf`):

```
GLUON_SITE_FEEDS="neanderfunk"
PACKAGES_NEANDERFUNK_REPO=https://github.com/Neanderfunk/packages.git
PACKAGES_NEANDERFUNK_BRANCH=v2021.1.x
PACKAGES_NEANDERFUNK_COMMIT=<commit>
```

Dann `neanderfunk-migrate-updatebranch` in `site.mk` oder
`image-customization.lua` eintragen. `<commit>` durch einen Commit des
Branches `v2021.1.x` ersetzen. Nutzt die Site schon andere Feeds,
`neanderfunk` an das vorhandene `GLUON_SITE_FEEDS` anhängen, statt es zu
ersetzen. Siehe auch [Feed einbinden](../README.md#feed-einbinden).
