neanderfunk-local-dns
=====================

Der dnsmasq des Knotens beantwortet feste Namen der Domain selbst. Clients
erreichen einen Dienst im Netz der Domain damit auch dann unter seinem Namen,
wenn kein Supernode erreichbar ist. Geschrieben für Gluon 2026.1.

Konfiguration
-------------

Nur in der Domain-Datei. Fehlt der Schlüssel, ändert das Paket nichts:

```lua
neanderfunk_local_dns = {
  { name = 'box.ffexample', ip4 = '10.39.0.80' },
  { name = 'info.ffexample', ip4 = '10.39.0.81', ip6 = 'fd00:39::81' },
},
```

| Feld | Bedeutung |
| --- | --- |
| `name` | vollständiger Name, klein geschrieben, mit mindestens einem Punkt |
| `ip4` | IPv4-Adresse |
| `ip6` | IPv6-Adresse, optional |

Was es einträgt
---------------

`821-neanderfunk-local-dns` läuft nach Gluons `820-dns-config`, bei jedem
`gluon-reconfigure`, also auch beim Domainwechsel. Es entfernt zuerst die
eigenen alten Einträge und setzt dann je Name in `/etc/config/dhcp`:

1. einen Abschnitt `domain` mit Name und Adresse (`nf_local_dns4_<n>`,
   `nf_local_dns6_<n>`),
2. in `list server` am dnsmasq-Abschnitt die Zeile `/<name>/`, zusätzlich zu
   den Servern aus `dns.servers`.

Die zweite Zeile verhindert, dass dnsmasq Anfragen zu dem Namen weiterleitet.
Ohne sie gehen AAAA und HTTPS an den Supernode, denn dafür gibt es keinen
lokalen Eintrag. Ist der Supernode weg, wartet der Client dann bis zum
Abbruch, obwohl die IPv4-Adresse bekannt ist.

Alle anderen Namen gehen weiter an die Server aus `dns.servers`, auch andere
Namen unter derselben Endung.

Grenzen
-------

- Der Name gilt nur für Clients, die den Knoten als DNS-Server fragen. Wer
  DNS over HTTPS oder ein festes "Privates DNS" benutzt, bekommt ihn nicht.
- Damit der Name auch über den Supernode aufgelöst wird, muss er dort
  zusätzlich eingetragen sein.

Tests
-----

`lua5.1 tests/upgrade_test.lua` aus dem Paketverzeichnis, ohne Gerät.

Geprüft am 27.12.2026 in einer VM mit Gluon 2026.1 (x86-64) ohne Netz: Wechsel
zwischen zwei Domains mit Einträgen und einer ohne, mehrfaches
`gluon-reconfigure`, A, AAAA und HTTPS ohne Supernode sofort beantwortet,
andere Namen weitergeleitet.
