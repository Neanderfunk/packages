neanderfunk-config-mode-theme
=============================

Ersetzt `gluon-config-mode-theme`: Layout (`view/theme/layout.html`) und
Stylesheet des Config-Mode. Das Theme ist responsiv bis Handybreite und hat
einen Dark Mode, der dem Browser folgt (`prefers-color-scheme`, kein eigener
Umschalter). Als Akzent dient Freifunk-Magenta `#D1005F`, Gelb `#FFB400`
markiert Fokus und Änderungen. Es gibt nur System-Schriften: Im Setup-Mode
hat der Client meist kein Internet, und Schriften kosten Flash.

Es gilt für jede Seite, die über das Layout läuft: Wizard, Erweiterte
Einstellungen, Information, Firmware-Upgrade und die Fehlerseiten 404/500.
Gestylt wird Gluons eigenes Markup (`gluon-web-model`-Templates, `admin/*`),
ohne dass eines davon geändert wird. Das Paket läuft auch allein, dann
bleibt es beim Wizard plus Erweiterten Einstellungen, nur im Layout dieses
Pakets. Die
Sammelseite kommt mit [neanderfunk-setup-mode](../neanderfunk-setup-mode/README.md).

Einbinden
---------

Beide Pakete liefern `view/theme/layout.html`. Deshalb muss Gluons Theme
raus, sonst bricht der Image-Build am Dateikonflikt ab:

```lua
packages {
    '-gluon-config-mode-theme',
    'neanderfunk-config-mode-theme',
}
```

`PROVIDES:=gluon-config-mode-theme` erfüllt die Abhängigkeit von
`gluon-config-mode-core`. So macht es auch
`ffgraz-config-mode-theme-funkfeuer` in den community-packages.

Geprüft im Lauf `26091206bro`: Die Abwahl `-gluon-config-mode-theme`
greift ohne Paketkonflikt. Im WDR3600-Image waren beide neanderfunk-Pakete
drin, `gluon-config-mode-theme` nicht.

Einzelheiten
------------

- **Menü:** Die Logik ist dieselbe wie bei Gluon. Oben stehen die sichtbaren
  Kategorien des Dispatcher-Baums, darunter die Seiten der aktuellen Kategorie
  als Reiter.
- **Cache:** CSS wird mit `?v=<Release>` geladen. `/static/` kommt ohne
  Cache-Control und mit festem Last-Modified. Ohne den Parameter behalten
  Browser nach einem Update das alte Stylesheet (vgl. `status-page/web-static-version`
  in [gluon-patches-packages](https://github.com/Neanderfunk/gluon-patches-packages),
  der dasselbe für Gluons Theme macht).
- **Texte:** Sie laufen über `i18n/*.po` dieses Pakets. Das Layout holt sie
  ausdrücklich mit `i18n('neanderfunk-config-mode-theme')`, weil der
  Dispatcher das Layout unter dem Paketnamen `gluon-config-mode-theme`
  rendert.
- **CSS:** Eine Datei für beide Pakete. Teil 1 ist Gluons Markup, Teil 2 die
  Sammelseite.
- **Hinweis auf der Upgrade-Seite:** Über `admin/upgrade` (auch unter
  `upgrade`, wenn die Sammelseite sie hochzieht) steht immer ein gelber Kasten.
  Er erklärt, dass der Datei-Upload im Anmeldefenster eines Handys oder
  Laptops (Captive Portal) nicht geht, und nennt die Adresse, über die die
  Seite gerade geöffnet wurde (`SERVER_ADDR`: 198.51.100.1 im Setup-WLAN,
  192.168.1.1 am Kabel). Der Portal-Browser von Android lässt keinen Upload
  zu, die Schaltfläche ist dort ohne Fehlermeldung wirkungslos. Ihn sicher zu
  erkennen geht nicht, deshalb erscheint der Hinweis immer. Am C25 im
  Setup-Mode geprüft, 14.09.2026 (deutsch und englisch).
- **Neustart-Seite nach dem Upgrade:** Unter Gluons Text „Die Firmware wird
  jetzt aktualisiert“ (`admin/upgrade_reboot`) steht, wie es weitergeht, mit
  Link auf die Adresse, über die die Seite kam (`SERVER_ADDR`, wie oben).
  Kommt der Knoten danach wieder im Setup-Mode hoch (Einstellungen
  nicht behalten, oder nie eingerichtet: `gluon-setup-mode.configured` ≠ 1),
  lädt die Seite nach 240 s `http://<Adresse>/cgi-bin/config` (meta refresh,
  19.11.2026). Mit „Einstellungen behalten“ an einem eingerichteten Knoten
  startet er im Normalbetrieb, die Adresse antwortet nicht mehr: dann kein
  Refresh, er würde auf einer Fehlerseite des Browsers enden; stattdessen der
  Hinweis, dass das so richtig ist, und wie man mit dem Reset-Knopf (etwa 10
  Sekunden) zurück in den Setup-Mode kommt.
  Offline mit Gluons Template-Parser gerendert (drei Fälle), noch nicht am
  Gerät geprüft.
- **Karte ohne Referer:** Das Layout setzt `<meta name="referrer"
  content="same-origin">`. Der Kachel-Proxy der Site (`tiles.ffdus.de`)
  beantwortet jeden Referer außerhalb der Kartendomains mit 403, auch den des
  Config-Mode (`http://192.168.1.1/`, `http://198.51.100.1/`); die Karte blieb
  in jedem Browser leer (Chromium meldete `ERR_BLOCKED_BY_ORB`). Ohne Referer
  liefert der Proxy die Kacheln. Gefunden am 30.09.2026 in QEMU, Gluon
  v2025.1.3. **Nicht `no-referrer`:** damit schicken Browser beim Absenden
  `Origin: null`, und gluon-web lehnt jedes Speichern ab („POST request with
  invalid Origin header“). `same-origin` behält Referer und Origin für den
  Knoten selbst und lässt sie nur bei fremden Adressen weg.
- **Standort veröffentlichen folgt den Koordinaten:** Im Standort-Schritt des
  Wizards (gluon-config-mode-geo-location) setzt ein kleines Skript den Haken
  bei „Knotenposition veröffentlichen“, sobald Breite oder Länge eingetragen
  werden, getippt oder per Klick in die Karte. Nur bei einer Änderung, nie
  beim Laden: Wer den Haken danach abwählt, behält das, und ein Knoten mit
  privater Position bleibt privat, solange niemand die Koordinaten ändert.
  gluon-web nimmt ausgeblendete Felder aus dem Dokument, deshalb sucht das
  Skript die Felder erst beim Ereignis (ein Listener am Dokument in der
  Capture-Phase). In Headless-Chromium an einer nachgebauten Seite geprüft,
  30.09.2026.

Platzbedarf
-----------

Schätzung (22.11.2026, Build 26112210bro). Methode und alle Pakete im
Vergleich: [docs/platzbedarf.md](../docs/platzbedarf.md).

- **Flash:** etwa 10 KB im squashfs (xz).
- **RAM dauerhaft:** nichts.
- **RAM kurzzeitig:** nur im Config-Mode (uhttpd/Lua je Seitenaufruf).

Lizenz
------

BSD-3-Clause, siehe [LICENSE](LICENSE).
