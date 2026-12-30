# Pakete prüfen, bevor sie in den Feed kommen

Für jedes Paket, das wir aus einem anderen Feed übernehmen, und für eigene
Pakete vor einem Release. Die Punkte stammen aus der Durchsicht aller Pakete
dieses Feeds am 22.12.2026. Sie fand fünf schwere, acht mittlere und einige
kleine Fehler, alle in Paketen, die auf den Testgeräten ohne Auffälligkeit
liefen. „Läuft“ ist also keine Prüfung.

Kurzfassung:

1. Herkunft, Lizenz und Abhängigkeiten festhalten.
2. Code ganz lesen, mit den Fragen unten.
3. Nachsehen, wie das Paket mit unseren anderen zusammenwirkt.
4. Den Fehlerfall herbeiführen, nicht nur den Normalfall laufen lassen.
5. Auf dem kleinsten Gerät und auf jeder Linie testen, die es bekommt.

## 1. Übernehmen

- [ ] **Brauchen wir eine Kopie?** Ein gepinnter Commit im fremden Feed macht
      weniger Arbeit. Eine Kopie lohnt sich erst, wenn wir etwas ändern.
- [ ] **Herkunft:** Repository, Pfad und volle Commit-ID in die README und in
      den ersten Commit. Zuerst unverändert übernehmen, Änderungen danach in
      eigenen Commits. Sonst lässt sich später nicht mehr vergleichen.
- [ ] **Lizenz und Urheber:** Lizenzdatei und Nennungen bleiben. Fehlt eine
      Lizenz, vor der Übernahme klären.
- [ ] **Offenes beim Original:** Issues, Pull Requests und Commits nach
      unserem Stand durchsehen.
- [ ] **Abhängigkeiten:** aus README und Makefile, dann mit dem Code
      vergleichen. Jedes aufgerufene Programm muss im Image sein
      ([Laufzeitfallen](gluon-laufzeit-fallen.md)).
- [ ] **Name und `CONFLICTS`:** eigener Name, `CONFLICTS` auf das Original,
      keine Datei, die schon ein anderes Paket mitbringt.
- [ ] **Passt es zu Gluon?** `scripts/gluon-compat-check.py` gegen den
      Gluon-Stand laufen lassen, für den wir bauen.
- [ ] **Platz:** Flash und RAM schätzen und in
      [platzbedarf.md](platzbedarf.md) eintragen.

## 2. Code lesen

Hinter jeder Frage steht, was sie bei uns gefunden hat.

### Wer kommt heran

Für jeden Dienst, jede Seite und jeden Port die Frage einmal je Netz und je
Betriebsart stellen. *(Bis 28.12.2026 fehlte sie hier. Das offene Setup-WLAN
lief monatelang, ohne dass jemandem auffiel, dass auch SSH darin offen war.)*

- [ ] **Jede Betriebsart:** Normalbetrieb, Setup-Mode, erster Start ohne
      Konfiguration. Im Setup-Mode läuft keine Firewall, und root hat kein
      Passwort.
- [ ] **Jedes Netz:** Client-WLAN, Mesh, WAN, LAN-Port, Setup-WLAN, und das
      Internet über die öffentliche IPv6 des Knotens.
- [ ] **Auch die Dienste der anderen:** Wer ein neues Netz aufspannt, prüft mit
      `netstat -lntup`, was dort schon lauscht, nicht nur den eigenen Dienst.
- [ ] Ist eine Firewall-Regel so eng wie möglich? Reden nur Nachbarn
      miteinander, gehört `src_ip = 'fe80::/64'` hinein.
- [ ] Sperren nach Schnittstelle, nicht nach Zieladresse, und immer für IPv4
      und IPv6.
- [ ] Beide Richtungen messen: Mit Sperre kommt man nicht durch, ohne sie
      schon. Sonst ist vielleicht nur das Messwerkzeug kaputt.

### Eingaben von außen

Von außen kommt alles, was nicht der Knoten selbst erzeugt: Antworten von
Nachbarn, Scans, Namen, Anfragen an die Statusseite, Downloads.

- [ ] Wird das Format geprüft, bevor der Wert in ein Kommando, einen
      Dateinamen, die uci oder eine Ausgabe geht? Erlaubte Zeichen aufzählen,
      nicht verbotene. *(domainhelper nimmt Nachbarn nur mit einer `node_id`
      aus 12 Hex-Zeichen und Domain-Codes nur aus `[A-Za-z0-9_-]`.)*
- [ ] Gibt es eine Obergrenze für Länge, Anzahl und Dauer?
      *([Manifest-Prüfung](manifest-haertung-pruefung.md).)*
- [ ] Kann eine Anfrage etwas anlegen? Jede Datei in `/tmp` ist RAM. *(Die
      Statusseite legte je angefragter MAC eine Datei an, auch für erfundene.
      Jetzt nur für bekannte Gateways, höchstens 64.)*

### Reboot, WLAN-Neustart, Abschalten

- [ ] Woran erkennt das Skript die Störung, und wann sieht der Normalbetrieb
      genauso aus? *(Schaltete ein Timer das Client-WLAN ab, hielt linkcheck
      das für einen Ausfall und startete den Knoten neu.)*
- [ ] Passiert nach dem Reboot dasselbe wieder? Mindestlaufzeit nach dem Boot
      und mehrere Fehlversuche verlangen.
- [ ] Ist ein Flash-Vorgang in jedem Zweig ausgeschlossen, auch in den
      Fehlerzweigen?
- [ ] Steht der Grund danach noch irgendwo? `nf_reboot_log` benutzen.
- [ ] Trifft die Maßnahme nur das Gestörte? *(domainhelper trennte manchmal
      die ganze Mesh-Bridge statt eines Ports.)*

### Abbruch mittendrin

- [ ] Was bleibt stehen, wenn das Skript an einer beliebigen Stelle endet:
      gestoppte Dienste, Marker, Sperren, halbe Dateien? *(Brach sysupgrade
      ab, blieb der Knoten ohne Netz und Watchdog. Nach Strg-C in `flash`
      blieben die Dienste aus.)*
- [ ] Wer räumt auf, wenn sich der Prozess per `exec` ersetzt hat?
- [ ] Hat jeder Aufruf, der hängen kann, eine Zeitgrenze (`iw`, Netz,
      Treiber)? Erbt er eine Sperre? *(Ein hängendes `iw` hielt die Sperre von
      linkcheck bis zum Reboot.)*
- [ ] Klappt der Notweg auch ohne Speicher? *(Der Watchdog sollte bei
      Speichermangel neu starten, brach dort aber selbst ab.)*

### Zeit

- [ ] Die meisten Router haben keine Uhr und starten mit falscher Zeit. Wird
      auf ntp gewartet, bevor Uhrzeit oder Wochentag zählen? *(weeklyreboot
      konnte nach dem Boot unnötig neu starten.)*
- [ ] Dauern werden mit `/proc/uptime` gemessen, nicht mit `date`.
- [ ] Kann ein Lauf länger dauern als sein Cron-Abstand? Dann eine Sperre.

### Zustand und Konfiguration

- [ ] Wird uci vor dem Schreiben neu gelesen? *(Im Setup-Mode schrieb ein
      Formular seine alte Kopie zurück, die Änderung des anderen ging still
      verloren.)*
- [ ] Kein `uci commit` im laufenden Betrieb, es schreibt auch fremde offene
      Änderungen fest.
- [ ] Bezieht sich eine Änderung nur auf das, was geändert wurde? *(Port-Rollen:
      Den ersten Port ändern nahm die ganze Gruppe mit.)*
- [ ] Bleibt etwas übrig, wenn das Paket später wieder entfällt (Marker,
      uci-Abschnitte, `sysupgrade.conf`)?
- [ ] **Dauerdienst in ucode:** Ruft er regelmäßig `gc()` auf? ucode zählt
      Verweise und gibt damit fast alles sofort frei, aber nicht, was im Kreis
      aufeinander verweist. Dafür reicht eine Funktion, die sich selbst als
      Callback übergibt. *(Shoutbox: ein Objekt je Abfrage, 270 kB am Tag.)*

### Mehr als einer

- [ ] Was passiert bei zwei Nachbarn, zwei Ports, zwei Domains? Und wenn nach
      dem ersten Fall noch einer kommt? *(domainhelper erkannte nach der ersten
      Trennung keine weitere Brücke.)*
- [ ] Was machen die anderen Knoten, wenn alle dieselbe Regel ausführen?
      *(Drei Knoten an einem Kabel: einer wechselte stündlich die Domain.)*
- [ ] Und bei weniger als erwartet: ein Band, ein LAN-Port, kein VPN, kein
      WAN? *(`channel autofix` brach auf Geräten nur mit 2.4 GHz ab.)*

### Doku

- [ ] Stimmt die README mit dem Code überein? Jede Zusage im Code suchen,
      vor allem solche für den Notfall. *(Der Reboot bei Speichermangel stand
      nur in der README.)*

## 3. Zusammenspiel mit unseren Paketen

Jedes Paket kann für sich richtig sein und zusammen mit einem anderen den
Knoten neu starten, so ap-timer und linkcheck. Vor der Übernahme den Feed danach durchsuchen, wer dasselbe anfasst:

| Gemeinsam benutzt | Wen es betrifft |
| --- | --- |
| Client-WLAN an und aus | linkcheck, wifi-blackout, ssid-changer, ap-timer, hotfix |
| `wifi`, `/etc/init.d/network` | gemeinsame Sperre `wifi_lock` |
| Reboot | `nf_reboot_log`, `nf_reboot_hard` aus neanderfunk-common |
| laufendes Update | Marker und Hooks unter `/usr/lib/autoupdater/` |
| lange laufende Prozesse | halten beim Flashen `/overlay` fest, in `upgrade.d` beenden |
| Cron-Minuten | nicht auf dieselbe Minute wie andere Jobs legen |
| Login-Banner, respondd, `/tmp`-Dateien | Namen mit Paket-Präfix |

## 4. Testen

- [ ] **Fehlerfall herbeiführen:** hängendes Programm, voller `/tmp`, kein
      neuer Prozess, abgebrochener Download, Strg-C, weggezogenes Kabel.
- [ ] **Gegenprobe:** Mit dem alten Stand muss der Test den Fehler zeigen.
      Sonst ist nicht klar, dass er ihn überhaupt sieht.
- [ ] **Zuerst simulieren,** wenn das Skript rebootet, trennt oder flasht, dann
      als Trockenlauf, dann am Testgerät. Festhalten, was nur simuliert ist.
- [ ] **Am kleinsten Gerät,** das das Paket bekommt, und an je einem mit DSA
      und mit swconfig, wenn es um Ports geht.
- [ ] **Auf jeder Linie einzeln.** Ein Test unter 2025.1 sagt wenig über
      2021.1. *(Beim Übertragen fand eine Prüfung über den Prozessnamen das
      laufende sysupgrade nicht, weil die alte busybox dort `sh` einträgt.)*
- [ ] **Ein echtes Update** per Autoupdater, wenn das Paket beim Update
      mitredet oder Prozesse dauerhaft laufen lässt.
- [ ] **Länger als ein Cron-Zyklus** laufen lassen, danach Log, freien RAM und
      Prozessliste mit vorher vergleichen.
- [ ] **Dauerdienste 24 Stunden messen,** `VmRSS` stündlich und mit der
      Hardware, für die sie da sind. Entscheidend ist, ob die Kurve flach wird.
      *(Das Leck der Shoutbox gab es nur mit MeshCore-Modul.)* Bei ucode zeigt
      `gc("count")` schon nach Minuten, ob die Zahl der Objekte wächst.
- [ ] **Ohne Reste testen:** geänderte Fassungen per `mount -o bind` aus
      `/tmp` einhängen, nach dem nächsten Reboot ist alles wie vorher. Befehle,
      die selbst `uci commit` machen (etwa `portrole`), sind davon nicht
      erfasst, deren Einstellungen vorher sichern.

- [ ] **Wechselt die Gluon-Version,** alle ausgewerteten Ausgaben und
      Log-Muster prüfen: [versionswechsel-pruefung.md](versionswechsel-pruefung.md).
      Ein Muster, das nichts mehr trifft, meldet sich nicht.

## 5. Danach

- [ ] Jeden Befund am Code nachlesen, bevor er als Fehler gilt.
- [ ] Denselben Fehler in den anderen Paketen und auf der anderen Linie
      suchen.
- [ ] Je Thema ein Commit, mit dem Grund im Text.
- [ ] `PKG_VERSION` oder `PKG_RELEASE` erhöht, sonst kommt die Änderung per
      apk nicht am Knoten an.
- [ ] `apk del` räumt auf, was das Paket in fremde Konfigurationen geschrieben
      hat, etwa Regeln in `/etc/config/firewall`.
- [ ] In die README: was geprüft ist, woran und wann, und was nicht.
- [ ] Neue technische Fallen in
      [gluon-laufzeit-fallen.md](gluon-laufzeit-fallen.md), neue Fragen hier
      ergänzen.
- [ ] Bei übernommenen Paketen vor jedem Release nachsehen, was sich beim
      Original seit unserem Commit geändert hat.
