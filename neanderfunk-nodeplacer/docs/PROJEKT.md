# nodeplacer: Projektübersicht

## Was das ist

Ein Gluon-Paket, mit dem die Community einzelne Knoten serverseitig in eine
andere Domain derselben Community verschiebt, etwa weil sie in der falschen
Domain laufen. Gesteuert wird das über eine signierte Steuerdatei
(`nodeplacer.manifest`) auf den Mirrors. Bedienung und Konfiguration stehen in
[../README.md](../README.md).

Paketname: **neanderfunk-nodeplacer** (Community-Präfix, D-029). Kommando,
UCI-Config, site.conf-Block und Steuerdatei heißen weiter `nodeplacer`.
Arbeitstitel war "domainswitch", siehe D-001 in [DECISIONS.md](DECISIONS.md).

## Herkunft und Pflege

Bis 18.09.2026 wurde das Paket außerhalb des Feeds entwickelt, zusammen mit
Skizzen, Hilfsskripten und Host-Tests, und von dort hierher gespiegelt.
Seitdem wird das Verzeichnis `neanderfunk-nodeplacer/` direkt im Feed
gepflegt, im Branch `v2025.1.x`. Ein Port für Gluon v2021.1.x liegt im Branch
`v2021.1.x` (seit 04.10.2026).

Der Manifest-Linter `lint-nodeplacer-manifest.py` (D-036), die Skizzen und
die Host-Tests sind nicht im Feed.

## Stand

| Methode / Fall | Stand |
|---|---|
| `domain` (Multi-Domain-Firmware, Ziel-Domain im Image) | am 20.11.2026 in einer x86-64-VM und auf einem Testgerät hin und zurück getestet, seitdem im Feld benutzt ([matrix-domainwechsel](../../docs/matrix-domainwechsel.md)) |
| `firmware` (Image der Ziel-Domain über den Autoupdater) | am 18.09.2026 erstmals auf echter Hardware (Xiaomi Mi 4A Gigabit), hin und zurück über den regulären stündlichen Cron, rund drei Minuten je Richtung, Konfiguration erhalten |
| Communitywechsel mit Zwischenfirmware | beschrieben ([HOWTO.md](HOWTO.md)), **noch nicht an Geräten erprobt** |

Getestet wurde bisher nur bei Neanderfunk. Erfahrung mit anderen
Site-Konfigurationen und Communities fehlt noch (D-038).
**PRs und Vorschläge willkommen.**

## Dokumente

| Dokument | Inhalt |
|---|---|
| [HOWTO.md](HOWTO.md) | **Hier anfangen.** Kurzanleitung für Admins: die Standardfälle, Communitywechsel mit Zwischenfirmware, Stolpersteine |
| [../README.md](../README.md) | das Paket: site.conf, Steuerdatei im Überblick, Dateien, Exit-Codes, Fehlersuche; Config-Mode-Tab "Nodeplacer" unter "Advanced settings" (per site.conf abschaltbar, D-039) |
| [MANIFEST-FORMAT.md](MANIFEST-FORMAT.md) | Format der Steuerdatei |
| [DESIGN.md](DESIGN.md) | Mechanismus, Ablauf, Sicherheit, Robustheit, Grenzen |
| [DECISIONS.md](DECISIONS.md) | Entscheidungs-Log mit Begründungen |
| [TESTING.md](TESTING.md) | Testprotokolle |
| [RESEARCH.md](RESEARCH.md) | Was Gluon 2023.2.x mitbrachte, mit Fundstellen im Quellcode (Recherche von 09/2026) |

## Grenzen

nodeplacer ist für Umzüge innerhalb einer Community gedacht. Umzüge in
Domains fremder Communities verlangen ein zwischen den Communities
abgestimmtes Verfahren (Registrierung in der Ziel-Domain, passende
Migrations-Firmware, Zeitpunkt). Knoten ohne Absprache in eine fremde Domain
zu schieben, ist ausgeschlossen. Details in [DESIGN.md](DESIGN.md),
Abschnitt 15.

## Kompatibilität

* Gluon v2025.1.x (Branch `v2025.1.x` dieses Feeds).
* Gluon v2021.1.x: Port im Branch `v2021.1.x` seit 04.10.2026 (D-038 hatte
  den Backport bis zu mehr Praxiserfahrung zurückgestellt). Ein Gluon
  "2021.2" gibt es nicht, die letzte 2021er-Reihe ist v2021.1.x.
* Entwickelt wurde das Paket ursprünglich gegen Gluon v2023.2.x; dafür wird
  im Feed nicht mehr gebaut.

## Ähnliche Projekte (andere Umsetzung)

* [gluon-hoodselector](https://gluon.readthedocs.io/en/latest/package/gluon-hoodselector.html)
  wählt die Domain dezentral anhand der Geokoordinaten des Knotens.
* [gluon-config-mode-domain-select](https://gluon.readthedocs.io/en/latest/package/gluon-config-mode-domain-select.html)
  lässt die Knotenbetreibenden die Domain im Config-Mode wählen.
* [gluon-scheduled-domain-switch](https://gluon.readthedocs.io/en/latest/package/gluon-scheduled-domain-switch.html)
  (Gluon-Core) schaltet eine ganze Domain zu einem Zeitpunkt auf eine andere um.
* [ffac-scheduled-sysupgrade](https://github.com/freifunk-gluon/community-packages/tree/v2023.2.x/ffac-scheduled-sysupgrade)
  zieht per Autoupdater ein Image von einem festen Server und flasht es
  zeitgesteuert.
* [ffac-change-autoupdater](https://github.com/freifunk-gluon/community-packages/tree/v2023.2.x/ffac-change-autoupdater)
  und das eigene [neanderfunk-migrate-updatebranch](../../neanderfunk-migrate-updatebranch/)
  setzen beim Upgrade den Autoupdater-Branch um.

Keines davon adressiert einzelne Knoten von einem Server aus. Diese Lücke
füllt nodeplacer.
