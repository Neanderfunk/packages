neanderfunk-ddhcpd
==================

Verteilter DHCP-Server auf den Knoten: Die Knoten einer Domain teilen sich
einen IPv4-Bereich in Blöcken und vergeben Adressen an ihre Clients selbst,
statt jede Anfrage zum DHCP-Server des Supernodes zu schicken.

![Ohne ddhcpd reicht der Router die Anfrage des Handys durch das VPN an den Supernode weiter. Mit ddhcpd antwortet der Router selbst aus einem eigenen Adressblock. Die Router sprechen untereinander ab, wem welcher Block gehört.](docs/bilder/adressvergabe.svg)

* Daemon: [Neanderfunk/ddhcpd](https://github.com/Neanderfunk/ddhcpd), Branch
  `neanderfunk` (Fork von
  [freifunk-gluon/ddhcpd](https://github.com/freifunk-gluon/ddhcpd); was der
  Branch ändert, steht dort in `NEANDERFUNK.md`).
* Paket: nach `ffgraz-ddhcpd` aus den
  [Gluon-community-packages](https://github.com/freifunk-gluon/community-packages)
  (Stand `61fd9019e013`, Maciej Krüger).

Aus dem Betrieb
---------------

Am ersten Tag nach der Umstellung, dem 9. Dezember 2026, vergaben die Router
gut ein Drittel aller IPv4-Adressen selbst (grün), den Rest weiter die
Supernodes (blau). Geräte, die schon vorher verbunden waren, behielten zunächst
ihre Adresse von den Supernodes. Der Anteil stieg deshalb über den Tag. Gezählt
sind nur Router mit diesem Paket.

![IPv4-Adressen nach Herkunft am 9. Dezember 2026: Um Mitternacht hatten rund 650 Geräte ihre Adresse vom Router und rund 1530 von den Supernodes, der Anteil vom Router lag bei 30 %. Am Abend waren es rund 910 und rund 1580, der Anteil lag bei 37 %.](docs/bilder/ipv4-herkunft.png)

Mehr zum Hintergrund, in Alltagssprache:
[Blogartikel auf neanderfunk.de](https://neanderfunk.de/schneller-online-im-freifunk-der-router-vergibt-die-adressen-jetzt-selbst/)

Domain-Konfiguration
--------------------

Alle Schlüssel gehen je Domain (Domain-Datei) oder für alle Domains in der
`site.conf`. Ohne `enabled = true` läuft der Daemon nicht.

```lua
ddhcpd = {
  enabled = true,
  -- Platzhalter, die echten Werte kommen aus dem Adressplan je Domain
  range = '10.51.72.0/21',           -- Bereich, den ddhcpd in Blöcken vergibt
  client_prefix4 = '10.51.64.0/20',  -- Client-Netz der Domain: daraus die Netzmaske (Option 1)
  router = '10.51.64.2',             -- Option 3
  dns = { '10.51.64.1', '10.51.64.2' }, -- Option 6
  -- optional, mit Vorgabe:
  -- block_size = 2,          -- Zweierpotenz der Blockgröße (0-7)
  -- block_timeout = 300,     -- Sekunden, bis ein nicht erneuerter Block frei wird
  -- learning_time = 30,      -- Lernphase nach dem Start, so lange vergibt der Knoten nichts
  -- dhcp_lease_time = 300,   -- Option 51
  -- spare_leases = 8,        -- so viele freie Adressen hält der Knoten vor
  -- tentative_timeout = 15,  -- Sekunden vom Ankündigen bis zum Besitz eines Blocks
  -- mtu = 1364,              -- Option 26 (Interface-MTU), 0 = aus
  -- foreign_prefix4 = { '10.51.64.0/20' }, -- Netze anderer DHCP-Server, Vorgabe client_prefix4
},
```

* `range` und `client_prefix4` müssen beide gesetzt sein, sonst bleibt
  ddhcpd aus (Meldung beim `gluon-reconfigure`).
* Die Netzmaske kommt nur aus `client_prefix4`. Nicht aus `prefix4`
  (bei uns site-weit `/8`, die Clients bekämen `/8`) und nicht aus `range`
  (bei `/21` läge der Router nicht mehr im Netz des Clients).
* Option 54 (Server-Identifier) ist `next_node.ip4`.
* Option 26 (Interface-MTU) ist ab Werk 1364, wie beim DHCP-Server der
  Gateways. Ohne sie bleiben die Clients bei 1500: Der Weg durch den Tunnel
  trägt weniger, eine ICMP-Meldung kommt nicht zurück, und TCP über IPv4
  hängt, sobald volle Pakete kommen (TLS). ddhcpd schickt die Option nur,
  wenn der Client sie anfragt (Option 55); wer sie nicht anfragt, ist nur
  durch MSS-Clamping am Gateway geschützt.
* Für Adressen außerhalb von `range`, die in `foreign_prefix4` liegen,
  antwortet ddhcpd nicht (Daemon `-F`, höchstens 8 Netze). Die gehören dem
  DHCP-Server des Supernodes, ein NAK von ddhcpd käme vor dessen ACK an und
  nähme dem Client seine Adresse. Ohne Angabe ist das `client_prefix4`;
  Adressen außerhalb des Client-Netzes bekommen weiter ein NAK. `{}` schaltet
  das ab (dann NAK für alles außerhalb von `range`). Ebenso schweigt ddhcpd
  bei einem REQUEST mit der Server-ID eines anderen Servers.
* `range` darf sich nicht mit dem Bereich überschneiden, den der
  DHCP-Server des Supernodes vergibt, und der darf Anfragen für Adressen aus
  `range` nicht bestätigen.

### Je Knoten (uci)

* `uci set ddhcpd.settings.disabled_local=1; uci commit ddhcpd` schaltet
  ddhcpd auf diesem Knoten ab, egal was die Domain sagt.
* Mehr Log: `uci set ddhcpd.settings.verbosity=2` (je Stufe ein `-v`), Ausgabe
  im `logread`.

Unterschiede zu ffgraz-ddhcpd
-----------------------------

* `enabled` und alle Werte je Domain; `enabled` wird bei jedem
  `gluon-reconfigure` aus der Domain geschrieben, damit ein Domainwechsel es
  mitnimmt. Ab Werk aus.
* Von Hand nur `disabled_local` und `verbosity` (siehe „Je Knoten“).
* Der Daemon hört an `local-node` (Zone `loc_client`, dort ist UDP 67 offen)
  und redet mit den anderen Knoten über `br-client`. An `br-client` (Zone
  `mesh`) bliebe UDP 67 zu, und ddhcpd vergäbe nie etwas. Die
  mmfd-Firewallregel ist entfallen.
* Router, DNS, Netzmaske und Lease-Zeit aus der Domain (die Lease-Zeit war
  bei ffgraz-ddhcpd fest 300 s, `dhcp_lease_time` wurde nicht benutzt).
* Interface-MTU (Option 26), Vorgabe 1364.
* Lernphase eigener Wert (Vorgabe 30 s statt `block_timeout`, also 300 s).
* `spare_leases` Vorgabe 8 statt 2.
* `check_site.lua` läuft beim Build (`BuildPackageGluon`).
* Gebaut mit `DDHCPD_STATISTICS`: Zähler für Roaming und DHCP
  (`ddhcpdctl -s`, `ddhcpdctl -m`); `neanderfunk-respondd` liest daraus
  `statistics.neanderfunk.ddhcpd`.
* `CONFLICTS:=ffgraz-ddhcpd`: beide installieren dieselben Dateien.

Test
----

`lua5.1 tests/upgrade_test.lua` aus dem Paketverzeichnis prüft
`500-neanderfunk-ddhcpd` mit Attrappen für `gluon.site` und `simple-uci`.

Platzbedarf
-----------

Schätzung (22.11.2026, Build 26112210bro). Methode und alle Pakete im
Vergleich: [docs/platzbedarf.md](../docs/platzbedarf.md).

- **Flash:** etwa 24 KB (ath79) bis 26 KB (arm64) im squashfs (xz).
- **RAM dauerhaft:** der Daemon `ddhcpd`: 128 KB eigener Speicher am TL-WR1043ND v2, 164 KB am M60 (Code als Datei-Seiten, etwa 0,9 bis 1,1 MB, nicht mitgezählt).
- **RAM kurzzeitig:** nichts Nennenswertes.

Lizenz
------

Daemon GPL-3.0 (wie freifunk-gluon/ddhcpd). Die Paketdateien stammen aus
ffgraz-ddhcpd und stehen wie dort unter MIT (`PKG_LICENSE:=GPL-3.0 MIT`; eine
eigene `LICENSE` liegt im Paket nicht).
