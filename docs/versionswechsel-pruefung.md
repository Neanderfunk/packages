# Wechsel der Gluon-Version: Muster und Auswertungen prüfen

Unsere Pakete suchen Zeilen im Kernel-Log, zerlegen Ausgaben von `batctl`,
`iw`, `iwinfo`, `ip` oder `swconfig` und zählen Prozesse. Mit einer neuen
Gluon-, OpenWrt- oder Kernel-Version kann sich jeder dieser Texte ändern. Ein
Muster, das nichts mehr trifft, meldet keinen Fehler: Der Check läuft weiter
und sieht nur nie wieder ein Problem.

Diese Liste stammt aus der Prüfung vom 27.12.2026 beim Umstieg auf 2026.1. Sie
gehört zu jedem Wechsel der Gluon-Version, vor dem ersten Release.

## Was die Prüfung gefunden hat

| Stelle | Befund | seit |
|---|---|---|
| `hostapd_pids` (hotfix) | `iwinfo` schreibt ohne Kanal `Channel: 0 (unknown GHz)` statt `Channel: unknown` | 2026.1 |
| `ath10k_rxhang` (hotfix) | `already restarting` gibt es nicht mehr, dafür gibt der Treiber mit `will shutdown driver` auf | 2025.1 |
| `dh_scan` (domainhelper) | Mesh-Interface ohne Kanal galt als 2.4 GHz, der Scan fand nichts | schon immer |

Zwei der drei Fehler waren älter als der Wechsel. Alle drei zeigten sich nur in
einem Sonderzustand, im Normalbetrieb sah alles richtig aus.

## Vorgehen

1. **Fundstellen sammeln.** Den ganzen Feed nach den Befehlen durchsuchen,
   dazu `dmesg`, `logread`, `/proc`, `/sys`, `nf-ps` und `nf-pgrep`.
2. **Ausgaben nebeneinander legen.** `scripts/ausgabeformate.sh` auf einem
   Testgerät der alten und einem der neuen Version laufen lassen, Dateien
   vergleichen.
3. **Die Auswertung selbst laufen lassen,** nicht nur Formate vergleichen:
   Funktionen aus den Skripten auf dem Gerät aufrufen und fragen, ob das
   Ergebnis stimmt. Der Fehler in `dh_scan` war nur so zu sehen, das Format
   hatte sich nicht geändert.
4. **Meldungen im Quelltext suchen.** Fehlerzeilen von Kernel, Treibern und
   hostapd kommen auf einem gesunden Gerät nicht vor. Also im Quelltext der
   Version nachsehen, die wirklich im Image steckt, und im ausgelieferten
   Modul (`strings`).
5. **Pfade und Prozessnamen** auf beiden Versionen abgleichen.
6. **Korrigieren, mit Test,** an dem die alte Fassung durchfällt. Alte und neue
   Schreibweise zulassen, solange beide Versionen im Feld sind.

## Worauf es ankommt

- [ ] **Sonderzustände abfragen:** kein Kanal, Kanal mit Radarprüfung (DFS),
      Radio aus, kein Mesh-Nachbar, kein VPN, keine IPv4-Adresse, kein
      Gateway. Dort ändern sich Ausgaben, ohne dass es auffällt.
- [ ] **Nicht nur gegen die Vorversion vergleichen,** sondern auch gegen die,
      für die das Muster geschrieben wurde. `already restarting` fehlte
      schon in 2025.1, ein Vergleich mit 2025.1 allein hätte es nicht gezeigt.
- [ ] **Auch neue Fehlermeldungen suchen,** nicht nur die alten bestätigen.
      Im Umfeld jeder gesuchten Zeile nachlesen, was der Treiber in diesem
      Fall heute tut und schreibt.
- [ ] **Neue Zeile im Log? Erst den alten Wortlaut suchen.** Der Kernel
      formuliert Meldungen um, ohne dass sich am Verhalten etwas ändert.
      Switch-Ports (DSA) meldeten mit Kernel 6.6 `failed (err=%d) to
      add|del object (id=%d)` und `to set attribute (id=%d)`, mit 6.12
      `Failed to add|del <Objekt> (object id=%d) with error: ...`. Wer nur
      den neuen Text sucht, hält einen alten Zustand für einen neuen Fehler.
      Vorher nachsehen, ob es für den Vergleichszeitraum überhaupt ein Log
      gibt.
- [ ] **WLAN-Treiber stehen nicht im Kernelbaum.** Sie kommen aus den
      Backports und sind neuer als der Kernel des Images. Kernel 6.6 aus
      dem Netz zeigt `already restarting` noch, das ausgelieferte Modul nicht.
- [ ] **Verschiedene Geräte nehmen:** DSA und swconfig, ath10k und mt76, ein
      und zwei Radios, mit und ohne VPN. Der Fehler in `dh_scan` zeigte sich
      nur auf einem von vier Geräten.
- [ ] **Fehlt etwas, erst auf dem Gerät nachsehen.** Gluon hat
      `tunneldigger-watchdog` nach 2023.2 abgegeben, bei uns kommt es aus
      anderer Quelle weiter mit. Im Gluon-Quelltext sah der Check tot aus, war es
      aber nicht.
- [ ] **Prozesse zählen:** Dienste laufen ab 2026.1 zusätzlich als `ujail` mit
      demselben Prozessnamen (hostapd, dnsmasq). Schwellen daraufhin prüfen.
- [ ] **Leere Ausgabe ist kein Ergebnis.** Bricht das Testskript ab oder kennt
      die busybox eine Option nicht (`cat -A`, `flock -w`), sieht das aus wie
      „kein Unterschied“. Jede Probe braucht einen Fall, der anschlägt.

## LAN-Ports einzeln auf der Archer-C7-Familie

Vor **jedem** neuen Gluon- oder OpenWrt-Pin prüfen, auch innerhalb einer
Version. Betroffen sind Archer C7 v2/v4/v5, A7 v5 und C5 v1. Beschreibung in
[neanderfunk-port-roles](../neanderfunk-port-roles/README.md#lan-ports-einzeln-hinter-swconfig).

- [ ] **Noch swconfig?** Steht das Modell in `board.d/02_network` (ath79) weiter
      mit `ucidef_add_switch` und denselben Ports? Weicht `board.json` ab, teilt
      das Skript nicht auf, die LAN-Ports wären tot.
- [ ] **Schon DSA?** Dann muss `024-neanderfunk-switch-ports-dsa` bereits in der
      ersten Firmware mit DSA stecken. Es schreibt die Namen auf `lan1` bis
      `lan4` um. Vorher prüfen, ob die Ports wirklich so heißen und
      `/etc/board.json` keinen Abschnitt `switch` mehr hat. Der Autoupdater
      ignoriert den Sprung der `compat_version` auf 1.1, die Knoten bekommen die
      Firmware also.
- [ ] **Gluon-Dateien unverändert?** `001-reset-uci`, `020-interfaces`,
      `021-interface-roles`, `110-network`, `115-swconfig`,
      `210-interface-mesh`, `300-firewall-rules`, `998-commit`,
      `gluon.util` (`get_role_interfaces`) und im Setup-Modus
      `gluon-setup-mode` mit `S20network`.
- [ ] **OpenWrt-Dateien unverändert?** `config_generate` (Abschnitte
      `switch` und `switch_vlan`), `/etc/init.d/network` (`init_switch`),
      `swconfig` mit `load` und der Treiber `ar8327`.
- [ ] **Host-Tests:** `lua5.1 tests/switchports_test.lua` und
      `lua5.1 tests/apply_test.lua` in `neanderfunk-port-roles`.
- [ ] **Im Image:** `024-neanderfunk-switch-ports-dsa`,
      `025-neanderfunk-switch-ports`, `230-neanderfunk-port-roles` und
      `neanderfunk/switchports.lua` sind in den Images aller fünf Modelle.
- [ ] **Am Gerät:** ein geteilter Testknoten bekommt das Update über den
      Autoupdater. Vorher und nachher vergleichen: `portrole`,
      `neanderfunk-switch-ports plan`, `swconfig dev switch0 show`, `batctl if`
      und die MAC-Adressen von `br-mesh_lan*`. Danach einmal in den Setup-Modus.

## Besser gar kein Text

Wo es geht, die Quelle nehmen, die für Programme gedacht ist: `ubus call …`
mit `jsonfilter`, `/sys/class/net`, `uci -q get`, die Lua- oder C-Schnittstelle
von iwinfo. Bei neuem Code zuerst danach suchen. Muss es Text sein, die Zeile
an einem festen Wort erkennen, nicht an der Spaltenbreite, und den
Sonderzustand im Kommentar festhalten.

Ergebnisse je Version stehen in
[gluon-2026.1-kompatibilitaet.md](gluon-2026.1-kompatibilitaet.md) und
[gluon-2025.1-kompatibilitaet.md](gluon-2025.1-kompatibilitaet.md).
