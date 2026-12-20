neanderfunk-txpowerfix (Sackgasse 2021.1)
=========================================

Port von `neanderfunk-txpowerfix` aus `v2025.1.x` (Entscheidung adorfer,
04.10.2026): Country-Logik und htmode bleiben, festgepinnte txpower-Werte
werden entfernt, ein neuer wird nie gesetzt.

Läuft als `/lib/gluon/upgrade/215-neanderfunk-txpower-fix` bei jedem
Reconfigure:

* **country** je Radio aus den eingestellten Kanälen (DE/JP/TW/US, Logik
  unverändert),
* **htmode**: bester 20-MHz-Mode auf 2.4 GHz, breitester 80/40-MHz-Mode auf
  5 GHz (5 GHz nur, wenn der Kanal nicht `auto` und der Outdoor-Mode aus ist),
  gelesen über das Lua-Binding von iwinfo; bleibt unberührt, solange
  `preserve_channels` gesetzt ist (`gluon-core`, Schreibweise von 2021.1),
* **txpower** wird **einmal je Knoten** entfernt (Marker
  `/lib/gluon/core/sysconfig/neanderfunk_txpowerfix_unpinned`), außer
  `gluon.wireless.preserve_txpower` ist gesetzt. Ohne Wert nimmt der Kernel je
  Kanal min(Hardware, Regdomain); ein festgepinnter Wert kann ihn nur senken.

Geschrieben wird nur die Konfiguration (`uci:save()`, `998-commit` committet).
Das alte Init-Skript und `txpowerfix.lua` (beim ersten Boot wifi down/up,
txpower als Zeilenindex von `iwinfo txpowerlist` gesetzt) sind weg, ebenso die
Dependency auf wireless-tools.

Hintergrund und Messungen: README von `neanderfunk-txpowerfix` in
`v2025.1.x`.
