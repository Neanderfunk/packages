neanderfunk-preserve-wifichannel
================================

Macht `wifi24.preserve_channels` aus der site.conf zum Default für Gluons
uci-Option `gluon.wireless.preserve_channels` und übernimmt nach einem Site-
oder Domainwechsel einmal die Kanäle der neuen Site, nach einem
Outdoor-Wechsel einmal die 5-GHz-Kanäle.

Einbinden
---------

`neanderfunk-preserve-wifichannel` in `image-customization.lua` aufnehmen und in
der site.conf

```
wifi24 = {
  preserve_channels = 1,
  ...
},
```

(steht bei uns schon so drin). Zahl oder Boolean, beides wird angenommen; der
Wert wird per `check_site.lua` geprüft.

Verhalten
---------

| Lage auf dem Knoten | was passiert |
| --- | --- |
| Schlüssel steht auf 0 oder 1 | bleibt, wie er ist, egal ob von Hand oder von Gluon gesetzt. Bestandsknoten ändern sich also nicht. |
| Schlüssel fehlt, Neuinstallation | Wert aus der Site, gesetzt sobald die Erstkonfiguration abgeschlossen ist (siehe unten) |
| Schlüssel fehlt, Bestandsknoten | Wert aus der Site, sofort - er greift schon in diesem Lauf |
| Site oder Domain gewechselt, Schlüssel steht auf 1 | Kanäle der neuen Site werden **einmal** eingetragen, der Schlüssel bleibt auf 1 |
| Outdoor ein- oder ausgeschaltet (oder Outdoor-Breite geändert), Schlüssel steht auf 1 | 5-GHz-Kanäle werden **einmal** eingetragen, die anderen Bänder bleiben, der Schlüssel bleibt auf 1 |
| Site setzt `wifi24.preserve_channels` nicht | nichts, es bleibt bei Gluons Verhalten |

Je Knoten abschalten:

```
uci set gluon.wireless.preserve_channels='0'
uci commit gluon
```

Kanal je Band behalten
----------------------

Gluons `preserve_channels` gilt für alle Radios. Dazu kommen je Band

```
gluon.wireless.preserve_channels_2g
gluon.wireless.preserve_channels_5g
```

Sie wirken **zusätzlich** zum globalen Schalter: Steht der auf 1, bleibt wie
bisher alles stehen. Steht er auf 0, bleiben Kanal, Kanalliste und Breite der
Radios stehen, deren Band einen eigenen Schlüssel auf 1 hat; die anderen
folgen der Site. Gesetzt werden sie vom Befehl `channel` aus neanderfunk-banner,
der dabei einen globalen Schalter auf 1 in die Band-Schlüssel überführt.

Gluon kennt diese Schlüssel nicht, `200-wireless` setzt die Radios also auch
zurück. Das Paket hält die Werte vorher fest und schreibt sie danach zurück,
auf demselben Weg wie beim Outdoor-Wechsel (Kanal und Kanalliste in `205`, vor
`neanderfunk-txpowerfix`; die Breite in `225`, danach). Ausnahmen wie beim
globalen Schalter: nach einem Site- oder Domainwechsel gelten einmal die
Kanäle der neuen Site, nach einem Outdoor-Wechsel einmal die 5-GHz-Kanäle;
die Schlüssel bleiben. Wie beim globalen Schalter wirkt das nur bei einem
vollständigen `gluon-reconfigure`.

Neuinstallation
---------------

Der erste `gluon-reconfigure` einer Neuinstallation läuft beim Erstboot im
Setup-Mode (`zzz-gluon-upgrade` über `S10boot`, das `gluon-setup-mode` in sein
rc.d verlinkt), also **vor** dem Config-Mode-Wizard. Würde der Schalter dort
schon gesetzt,

* blendete der Wizard den Outdoor-Schritt aus (`0250-outdoor.lua` fragt
  `preserve_channels` ab), und
* ließe der Reconfigure-Lauf des Wizards die Kanäle stehen, auch die einer
  dort gewählten Domain.

Deshalb wird beim Erstboot nur vorgemerkt (in `/lib/gluon/core/sysconfig/`, das
einen Stromzyklus zwischen Erstboot und Wizard übersteht) und im nächsten
Lauf eingelöst, nachdem `200-wireless` Outdoor- und Domain-Wahl eingetragen
hat. Wird der Setup-Mode übersprungen (`setup_mode.skip`), kommt kein Wizard;
dann wird noch im ersten Lauf gesetzt, nach `200-wireless`. `setup_mode.skip`
wird dafür direkt aus der Site gelesen: Gluons `300-setup-mode`, das `configured` setzt, läuft erst nach diesem Paket.

Site- oder Domainwechsel
------------------------

Die Domains haben nicht alle dieselben Kanäle (überwiegend 9/44, daneben 1/36
und 9/48). Mit `preserve_channels=1` behielte ein Knoten
nach einem Wechsel seine alten Kanäle und funkte am WLAN-Mesh seiner neuen
Nachbarn vorbei.

Das Paket merkt sich nach jedem Lauf `<site_code>/<gluon.core.domain>`. Ist
beides beim nächsten Lauf anders (nach `gluon-switch-domain`, auch aus dem
nodeplacer, oder mit dem Image einer anderen Site), wird der Schalter für
**genau diesen Lauf** aufgehoben: `200-wireless` trägt die Kanäle der neuen
Site ein, danach steht er wieder auf 1. Unterm Strich ändert sich an ihm
nichts: Aufheben und Wiedersetzen liegen beide nur im uci-Delta, committet wird
erst von Gluons `998-commit`. Bricht ein Lauf vorher ab, gibt es keinen Commit,
und das Delta in `/tmp` ist mit dem Reboot weg.

**Ausnahme: Umstieg von Single- auf Multi-Domain in dieselbe Domain.** Beim
ersten Update von einer Single-Domain-Firmware wechselt der site_code (z. B.
`dus-23_dusuks` mit leerer Domain auf `ffnef/23_dusuks`), die Domain bleibt
aber dieselbe. Endet der alte site_code auf `-<neue Domain>` und war die alte
Domain leer oder dieselbe, gilt das nicht als Wechsel: die Kanäle bleiben, wo
`preserve_channels` steht. Bis Version 3 setzte dieser Umstieg die Kanäle auf
die der Domain zurück (gesehen im Feld mit 26112715sta, 01.12.2026,
von Hand geplante Kanäle weg). Landet ein Knoten in einer anderen Domain,
etwa weil neanderfunk-domain-from-legacy sie nicht erkannt hat, bleibt es ein
Wechsel.

**Ausnahme: Wechsel über das LAN-Mesh.** Wechselt neanderfunk-domainhelper
(`follow`) die Domain, weil das Netz über ein Kabel aus der anderen Domain
kommt, bleiben die WLAN-Kanäle: Die WLAN-Nachbarn wechseln mit und finden sich
auf denselben Kanälen wieder. Dazu schreibt es vorher
`/lib/gluon/core/sysconfig/neanderfunk_preserve_wifichannel_keep` mit
`<site_code>/<neue Domain>`. Passt das beim nächsten Lauf zum Wechsel, wird
nichts aufgehoben; die Kanäle bleiben also genau dort, wo `preserve_channels`
oder ein `preserve_channels_<band>` steht, die anderen folgen der neuen Domain.
Die Marke wird bei jedem Lauf entfernt, sie gilt nur einmal.

Outdoor-Wechsel
---------------

Outdoor betrifft nur das 5-GHz-Radio: Kanal `auto` aus `wifi5.outdoor_chanlist`
(bei uns 100-140, also DFS-Kanäle mit Radarprüfung), `country3=0x4f` (Regdomain
auf die draußen erlaubten Kanäle gefiltert), 5-GHz-Mesh aus. Mit
`preserve_channels=1` setzt Gluons `200-wireless` davon nur `country3` und das
Mesh um, Kanal, Kanalliste und Breite bleiben stehen: ein Innenkanal wie 44
unter Outdoor-Regdomain, und zurück auf Indoor bliebe 5 GHz auf `auto`.

Das Paket merkt sich deshalb auch den Outdoor-Stand (`gluon.wireless.outdoor`
und die Outdoor-Breiten `outdoor_<radio>_htmode`). Ändert er sich, wird der
Schalter wie beim Domainwechsel für einen Lauf aufgehoben. Die anderen Bänder
bleiben dabei stehen: Kanal, Kanalliste und Breite der Nicht-5-GHz-Radios
werden vorher festgehalten und danach zurückgeschrieben: Kanal und Kanalliste
gleich nach `200-wireless`, weil `neanderfunk-txpowerfix` die Country aus dem
2.4-GHz-Kanal ableitet (Kanal 13 -> JP), die Breite nach txpowerfix.

Das wirkt bei jedem vollständigen `gluon-reconfigure`:

| Wo wird umgeschaltet? | wirkt? |
| --- | --- |
| Config-Mode-Wizard | ja; den Outdoor-Schritt gibt es bei `preserve_channels=1` nur mit dem Gluon-Patch (siehe unten) |
| Erweiterte Einstellungen | ja (speichert mit `gluon-reconfigure`); Schalter ebenfalls nur mit dem Patch |
| per SSH: `uci set gluon.wireless.outdoor=…` + `gluon-reconfigure` | ja |

**Das 5-GHz-Mesh fasst das Paket nicht an.** Beim Ausschalten von Outdoor
löscht der Wizard die Mesh-Sektionen selbst, die Erweiterten Einstellungen
setzen die Mesh-Checkbox, und in 2025.1 kommt das Mesh über die Rollen
(`gluon.band_5g.role`) ohnehin wieder. (Unter Gluon 2023.2 musste man das
5-GHz-Mesh nach einem Rückweg per SSH selbst einschalten; siehe das README im
Branch `v2023.2.x`.)

Grenzen: Outdoor-Schalter in der Oberfläche
-------------------------------------------

Upstream blendet `gluon-web-wifi-config` den Outdoor-Schalter in den
Erweiterten Einstellungen bei `preserve_channels=1` aus (`wifi-config.lua`,
Bedingung `not wireless.preserve_channels(uci)`), der Wizard seinen
Outdoor-Schritt (`0250-outdoor.lua`). Das liegt in Gluon selbst, nicht in
diesem Paket. Unsere Images enthalten dafür den Patch
`gluon-config-mode/outdoor-schalter` aus
[gluon-patches-fixes](https://github.com/Neanderfunk/gluon-patches-fixes):
Schalter und Wizard-Schritt hängen dann nur noch an der Hardware (Outdoor-Gerät
mit 5 GHz). Ohne den Patch ist der Wizard-Schritt nur bei einer
Neuinstallation sichtbar, weil der Schalter erst danach gesetzt wird.

Technik
-------

* `185-neanderfunk-preserve-wifichannel` - vor `190-preserve-wireless-channels`
  (legt den Schlüssel mit 0 an, wenn er fehlt) und vor `200-wireless`:
  fehlenden Schlüssel setzen bzw. vormerken, bei Site-/Domainwechsel aufheben,
  Werte der Bänder mit eigenem Schlüssel festhalten.
* `205-neanderfunk-preserve-wifichannel` - gleich nach `200-wireless`, vor
  `neanderfunk-txpowerfix`: bei einem reinen Outdoor-Wechsel Kanal und
  Kanalliste der übrigen Bänder zurückschreiben, ebenso die der Bänder mit
  eigenem Schlüssel.
* `225-neanderfunk-preserve-wifichannel` - nach `200-wireless` und nach
  `neanderfunk-txpowerfix` (215): Breite der übrigen Bänder zurückschreiben,
  Aufhebung zurücknehmen, Vormerkung einlösen, Site/Domain- und
  Outdoor-Stand merken.

`neanderfunk-txpowerfix` lässt htmode stehen, solange `preserve_channels`
gesetzt ist. Im Lauf eines Wechsels sieht es den aufgehobenen Schalter und
setzt die Breite wie nach jeder Neukonfiguration.

Hintergrund
-----------

Gluon schreibt bei jedem Update Kanal, Kanalliste und Kanalbreite neu (Doku:
*"During upgrades the wifi channel of the 2.4GHz and 5GHz radio will be restored
to the channel configured in the site.conf. The channel width will be reset to
Gluon's default."*). Verhindern lässt sich das nur mit

```
uci set gluon.wireless.preserve_channels='1'
```

Das ist seit der Einführung 2016 (Gluon 388d264f, v2016.2) eine reine
uci-Option. **`wifi24.preserve_channels = 1` in der site.conf wird von Gluon
nirgends gelesen und hat nie gewirkt**, weder in v2023.2.6 noch in v2025.1.3.
Am 10.09.2026 standen 7 von 9 Testknoten auf 0; nur die zwei, bei denen jemand
den Schalter von Hand gesetzt hatte, behielten abweichende Kanäle.

Platzbedarf
-----------

Schätzung (22.11.2026, Build 26112210bro). Methode und alle Pakete im
Vergleich: [docs/platzbedarf.md](../docs/platzbedarf.md).

- **Flash:** etwa 1,5 KB im squashfs (xz).
- **RAM dauerhaft:** nichts.
- **RAM kurzzeitig:** nur beim Start nach einem Update (Upgrade-Skripte).

Lizenz
------

BSD-3-Clause, siehe `LICENSE`.
