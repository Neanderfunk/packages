neanderfunk-config-mode-theme
=============================

**Branch v2021.1.x (Sackgasse):** unverändert aus v2025.1.x. Das
Config-Mode-Framework von Gluon 2021.1 (gluon-web, gluon-web-model,
gluon-config-mode-core) ist bis auf zwei Klassen, die dieses Theme nicht
nutzt, dasselbe. Das Layout schickt wie 2025.1 `text/html` (Gluons eigenes
Theme in 2021.1 schickt XHTML). Das Image ist nur englisch, die Kataloge für
de/fr werden also nicht installiert.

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
bleibt es beim Wizard plus Erweiterten Einstellungen, nur modern gestylt. Die
Sammelseite kommt mit [neanderfunk-setup-mode](../neanderfunk-setup-mode/README.md).

Einbinden
---------

Beide Pakete liefern `view/theme/layout.html`. Deshalb muss Gluons Theme
raus, sonst bricht der Image-Bau am Dateikonflikt ab:

```lua
packages {
    '-gluon-config-mode-theme',
    'neanderfunk-config-mode-theme',
}
```

`PROVIDES:=gluon-config-mode-theme` erfüllt die Abhängigkeit von
`gluon-config-mode-core`. So macht es auch
`ffgraz-config-mode-theme-funkfeuer` in den community-packages.

Einzelheiten
------------

- **Menü:** Die Logik ist dieselbe wie bei Gluon. Oben stehen die sichtbaren
  Kategorien des Dispatcher-Baums, darunter die Seiten der aktuellen Kategorie
  als Reiter.
- **Cache:** CSS wird mit `?v=<Release>` geladen. `/static/` kommt ohne
  Cache-Control und mit festem Last-Modified. Ohne den Parameter behalten
  Browser nach einem Update das alte Stylesheet (vgl. `web-static-version.patch`
  im Firmware-Repo, der dasselbe für Gluons Theme macht).
- **Texte:** Sie laufen über `i18n/*.po` dieses Pakets. Das Layout holt sie
  ausdrücklich mit `i18n('neanderfunk-config-mode-theme')`, weil der
  Dispatcher das Layout unter dem Paketnamen `gluon-config-mode-theme`
  rendert.
- **CSS:** Ein File für beide Pakete. Teil 1 ist Gluons Markup, Teil 2 die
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
- **Karte ohne Referer:** Das Layout setzt `<meta name="referrer"
  content="same-origin">`. Der Kachel-Proxy der Site (`tiles.ffdus.de`)
  beantwortet jeden Referer außerhalb der Kartendomains mit 403, auch den des
  Config-Mode (`http://192.168.1.1/`, `http://198.51.100.1/`); die Karte blieb
  in jedem Browser leer (Chromium meldete `ERR_BLOCKED_BY_ORB`). Ohne Referer
  liefert der Proxy die Kacheln. Gefunden am 30.09.2026 in QEMU, Gluon
  v2025.1.3. **Nicht `no-referrer`:** damit schicken Browser beim Absenden
  `Origin: null`, und gluon-web lehnt jedes Speichern ab („POST request with
  invalid Origin header"). `same-origin` behält Referer und Origin für den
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

Lizenz
------

BSD-3-Clause, siehe [LICENSE](LICENSE).
