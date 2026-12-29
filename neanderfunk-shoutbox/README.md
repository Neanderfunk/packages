# neanderfunk-shoutbox

Ein Chat im Browser für die Nachbarschaft. Er läuft auf dem Freifunk-Router und braucht kein Internet. Steckt am Router ein MeshCore-Modul, kann man von der Seite aus auch in ausgewählten
MeshCore-Kanälen lesen und schreiben.

**Neu und in Erprobung** (Stand 29.12.2026). Als MeshCore-Modul ist bisher ein Heltec V4 erprobt, der Chat zwischen Routern mit zwei Shoutboxen.
Diese Beschreibung gilt ab Version 7 des Pakets.

*English: a browser chat on a Freifunk router that works without internet access. It can also use a MeshCore USB companion plugged into the router. It is not a MeshCore bridge, internet gateway or
repeater. This documentation is in German, the chat page and its help are also in English.*

## Was es ist

- **Ein Chat ohne App und ohne Anmeldung:** WLAN verbinden, Seite öffnen, schreiben.
- **Lokal:** Er läuft weiter, solange die Router vor Ort Strom haben und sich gegenseitig erreichen.
- **Zum Basteln:** Das MeshCore-Modul ist freiwillig. Ohne Modul bleibt der Chat im Freifunk-Netz.
- **Öffentlich:** Alle, die die Seite öffnen können, lesen mit. Im Domainfunk und in den MeshCore-Kanälen sind es noch mehr Leute.

## Was es nicht ist

- **Keine Brücke zwischen MeshCore-Netzen.** Durch das Freifunk-Netz laufen keine MeshCore-Pakete.
- **Kein Internet-Gateway.** Kein MQTT, kein zentraler Server, keine Verbindung zur MeshCore-App.
- **Kein Repeater.** Der Router stellt das Weiterleiten im Modul ab, solange er es einrichten darf.
- **Kein Automat.** In einen MeshCore-Kanal kommt nur, was jemand dort eintippt.
- **Kein Notrufsystem.** Ob eine Nachricht ankommt, ist nicht garantiert. Im Notfall 112 anrufen.
- **Kein Ersatz für ein eigenes MeshCore-Gerät.** Hier teilen sich mehrere Leute ein Modul.

## Was passiert mit einer Nachricht?

![Das Handy erreicht im Freifunk-WLAN den Router. Eine Nachricht unter @lokal bleibt dort, @domainfunk geht zu Shoutboxen anderer Freifunk-Router, @meshcore geht über USB an ein MeshCore-Modul und von dort per Funk ins MeshCore-Netz.](docs/bilder/weg-einer-nachricht.svg)

Die Seite hat mehrere Bereiche. Wer schreibt, wählt selbst, wohin die Nachricht geht:

| `@lokal` | `@domainfunk` | `@meshcore` |
|---|---|---|
| ![Bereich "Dieser Router" mit drei Nachrichten](docs/bilder/lokal.png) | ![Domainfunk: neben den Namen steht, an welchem Router jemand schreibt](docs/bilder/domainfunk.png) | ![MeshCore-Kanal: eine eigene Nachricht wartet noch aufs Senden](docs/bilder/meshcore.png) |
| Bleibt auf diesem Router. | Geht an alle Shoutboxen derselben Freifunk-Domain. | Geht über das Modul in einen offenen MeshCore-Kanal. |

Alle Namen und Nachrichten in den Bildern sind erfunden.

## Wer kann das lesen und benutzen?

![Anna und Ben sind in derselben Mesh-Wolke wie Router 1 und können dessen Seite öffnen, dort auch MeshCore lesen und schreiben. Cem ist in einer anderen Wolke derselben Domain. Die Supernodes lassen den Domainfunk durch und sperren die Seite. Aus anderen Domains und aus dem Internet ist nichts erreichbar.](docs/bilder/reichweite.svg)

- **Aus dem Internet ist die Seite nicht erreichbar.** Sie hat nur eine Adresse, die es außerhalb des Freifunk-Netzes nicht gibt.
- **Der Router selbst begrenzt die Seite auf die Freifunk-Domain,** nicht auf die Router vor Ort. Eine Domain kann eine ganze Stadt sein, ihre Teile hängen über Tunnel durchs Internet zusammen.
- **Die engere Grenze ziehen die Supernodes.** Beim Neanderfunk sperren sie die Seite zwischen den Mesh-Wolken, sie öffnet sich also nur vor Ort. Ohne diese Sperre könnte die ganze Domain die Seite öffnen
  und darüber in die MeshCore-Kanäle schreiben.
- **Andere Communitys brauchen die Sperre auf ihren eigenen Supernodes,** siehe [Anleitung](docs/supernode.md).
- **Die Sperre gilt für unsere Standardeinstellung.** Wer es darauf anlegt, kommt an ihr vorbei.
- **Vor Ort kann sie zu viel sperren:** Läuft der Weg zwischen zwei benachbarten Routern gerade über den Tunnel, ist die Seite auch dort nicht erreichbar.

**Schreib nichts Privates.** Alles hier ist öffentlich, und die Namen prüft niemand.

## Ich komme von MeshCore

### Ist das eine MeshCore-Internet-Bridge?

Nein. Das Modul am Router ist ein ganz normaler Companion, den sich mehrere Leute über eine Webseite teilen. Freifunk ist nur der Weg für die letzte Meile, vom Handy zum Modul.

![Zwei Freifunk-Router mit je einem MeshCore-Modul. Durch das Freifunk-Netz läuft zwischen ihnen nur der Domainfunk, keine MeshCore-Nachricht. Die Module hören sich nur per MeshCore-Funk, direkt oder über Repeater.](docs/bilder/keine-bruecke.svg)

Die Seite zeigt aber an, was das Modul in seinen eingestellten Kanälen empfängt. Lesen und dort schreiben können alle, die die Seite öffnen können. Gedacht ist das für die Router vor Ort, dafür sorgt die Sperre
an den Supernodes. In einer Community ohne diese Sperre geht es aus der ganzen Domain.

### Schadet das unserem Netz?

Für das MeshCore-Netz ist der Router ein einzelner Companion, an dem mehrere Leute schreiben. Damit das nicht zu viel wird, gibt es Grenzen:

- **Zwischen zwei Nachrichten im selben Kanal ist Pause,** für alle Leute am Router zusammen: eine Minute als Vorgabe, mindestens 10 Sekunden. Beim Neanderfunk sind es im eher lokalen `#neanderfunk` 10 Sekunden, in `#nrw` 60.
  Höchstens fünf Nachrichten je Kanal warten.
- **Höchstens 10 % Sendezeit:** Nach jeder Nachricht schweigt der Router mindestens neunmal so lange, wie sie gedauert hat, und zwar in allen Kanälen. Nach einer vollen Nachricht sind das rund 20 Sekunden.
- **Eine volle Nachricht belegt den Funkkanal knapp 2 Sekunden** (gerechnet für SF8 und 62,5 kHz). Jeder Repeater, der sie weiterleitet, braucht noch einmal so lange, wie bei jeder anderen Nachricht.
- **Regionen werden beachtet:** Jeder Kanal kann einen Scope haben. Dann leiten nur Repeater weiter, die diese Region kennen.
- **Der Dienst verschickt keine Adverts** und schreibt nichts von selbst.
- **"Public" bleibt unberührt.** Es gibt nur die Kanäle, die für den Router eingestellt sind.

Die Grenze gilt je Router. Stehen mehrere Router mit Modul in Funkreichweite, sendet jeder für sich.

Stört euch trotzdem etwas, schreibt uns: projekt@neanderfunk.de.

### Woran erkenne ich eine Nachricht aus der Shoutbox?

Absender ist das Modul des Routers, dahinter steht der Name der Person, zum Beispiel `MUSTER-1234: Anna: Hallo`. Beim Neanderfunk beginnen die Module mit `DE-NW-FFNEF-`. Der Name der Person ist frei gewählt und
nicht geprüft. Eine Direktnachricht an das Modul liest niemand, der Dienst verwirft sie. Das gilt auch, wenn die App sie als zugestellt anzeigt.

### Was macht der Router mit meinem Modul?

**Wichtig vor dem Anstecken:** Der Router stellt das Modul auf seine Vorgaben ein, auch wenn es schon eingerichtet ist. Wer das nicht möchte, setzt vor dem Anstecken `provision=0` (siehe [Abschalten](#abschalten)).

| Im Modul | Normal | Mit `provision=0` |
|---|---|---|
| Name | wird geändert | bleibt |
| Frequenz und Funkwerte | werden geändert | bleiben |
| Sendeleistung | wird geändert und begrenzt | bleibt, der Router begrenzt sie nicht |
| Region | wird geändert, wenn eine vorgegeben ist | bleibt |
| Repeat | wird ausgeschaltet | bleibt, wie es ist |
| Duty Cycle, RX Delay, Path Hash Mode, CAD | werden geändert | bleiben |
| Kanäle | fehlende kommen dazu, vorhandene bleiben | ebenso |
| Standort | wird eingetragen, wenn er am Router freigegeben ist | ebenso |
| Uhrzeit | wird gestellt | ebenso |

Ob das Modul den Standort aussendet, wird im Modul eingestellt. Alle Werte stehen unter [MeshCore-Modul einrichten](docs/technik.md#meshcore-modul-einrichten).

Solange das Modul am Router steckt, sollte man es nicht nebenbei für anderes nutzen: Direktnachrichten und Nachrichten aus anderen Kanälen holt der Dienst ab und verwirft sie.
Wie viele es in den letzten 24 Stunden waren, steht auf der Seite "MeshCore-Status" in der "Statistik für Nerds". Der Kanal "Public" ist dort einzeln gezählt:
Die Shoutbox zeigt ihn nicht. Wer dort mitreden möchte, braucht ein eigenes MeshCore-Gerät.

## Ich komme vom Notfunk oder Amateurfunk

### Hilft das im Notfall?

Ein wenig, als Ergänzung in der Nachbarschaft. Fällt nur das Internet aus, können sich Leute im Freifunk-WLAN weiter verständigen, ohne vorher etwas zu installieren. Mit Modul kann das so weit reichen wie
das MeshCore-Netz in der Gegend.

Verlassen sollte sich darauf niemand:

- Ohne Internet reicht der Domainfunk nur bis zu den Routern der eigenen Mesh-Wolke.
- Router und Modul brauchen Strom. Batterien sind im Paket nicht enthalten ;-)
- Ob eine Nachricht über MeshCore ankommt, zeigt die Seite nicht. "Gesendet" heißt nur, dass das Modul sie übernommen hat.
- Niemand ist verpflichtet mitzulesen, und es gibt keinen Vorrang für dringende Nachrichten.
- Namen sind nicht geprüft. Es gibt keine Verbindung zu Leitstellen oder Behördenfunk.

### Womit wird gesendet?

Mit dem MeshCore-Modul auf 869,618 MHz, SF8 und 62,5 kHz Bandbreite. Die Sendeleistung stellt der Router ein und begrenzt sie bei Modulen mit eigenem Verstärker, soweit er das Modell kennt. Die Werte je
Modul stehen unter [Technik](docs/technik.md#sendeleistung-und-boards-mit-verstärker).

## Ich komme von Freifunk

### Was ist MeshCore?

Ein Funknetz für kurze Textnachrichten. Kleine Geräte geben sie von einem zum nächsten weiter, ohne Internet und Mobilfunk. Mehr dazu auf [meshcore.io](https://meshcore.io).

### Brauche ich dafür ein Modul?

Nein. Ohne Modul gibt es "Dieser Router" und den Domainfunk. Die MeshCore-Kanäle erscheinen, sobald ein passendes Modul steckt.

### Wie finde ich die Seite?

Über den Menüpunkt "Shoutbox" auf der Statusseite des Routers, ab Gluon 2026.1. Es lohnt sich, die Adresse für den Router zu Hause als Lesezeichen zu speichern. Die Hilfe auf der Seite zeigt sie an.

### Was wird gespeichert?

Die letzten 50 Nachrichten je Bereich, nur im Arbeitsspeicher des Routers. Nach einem Neustart sind sie dort weg, im Domainfunk holt der Router sie von den anderen wieder. Im Log stehen keine Nachrichten.
Was über MeshCore gesendet wurde, können andere Geräte gespeichert haben.

## Was zeigt der MeshCore-Status?

Eine eigene Seite zeigt, wie das Modul eingestellt ist, welche Repeater es hört und wie viel los ist. Personen werden nur gezählt, PIN und Adressbuch erscheinen nicht.

![Statusseite des MeshCore-Moduls mit Einstellungen, laufenden Werten, gehörten Repeatern und einer Statistik, alles mit erfundenen Daten](docs/bilder/status.png)

## Installieren

**Steckt schon ein MeshCore-Modul am Router,** zieh es vorher ab, wenn es seine Einstellungen behalten soll. Dann installieren, `provision=0` setzen (siehe [Abschalten](#abschalten)) und erst danach wieder
anstecken.

Wir bieten das Paket für Router ab 256 MB RAM an, dazu für einzelne Modelle mit 128 MB. Installiert wird per SSH, auf einem Router mit Gluon 2026.1 und unserem Paketfeed. Die zweite Zeile zeigt, ob es das
Paket für deinen Router gibt und in welcher Version:

    apk update
    apk list neanderfunk-shoutbox
    apk add neanderfunk-shoutbox

Das Paket richtet Benutzer, Rechte, Firewall und Multicast-Filter selbst ein. Danach läuft die Shoutbox, wenn eure Community sie nicht abgeschaltet hat. WLAN, Mesh und VPN laufen weiter. Für das MeshCore-Modul
braucht der Router einen USB-Anschluss, das Modul die Firmware "Companion" für USB. Fehlt der USB-Treiber im Image, zusätzlich `kmod-usb-acm` installieren.

- **Neuere Fassung holen:** `apk upgrade neanderfunk-shoutbox`, immer mit dem Paketnamen. Eigene Einstellungen in `/etc/config/shoutbox` bleiben, die neue Vorgabe liegt dann als `shoutbox.apk-new` daneben.
- **Entfernen:** `apk del neanderfunk-shoutbox`. Das schließt auch die Firewall wieder.
- **Nach einem Firmware-Update ist ein nachinstalliertes Paket weg** und muss neu installiert werden. `/etc/config/shoutbox` bleibt erhalten.

## Eigene Kanäle für eure Community

Beim Neanderfunk sind zwei MeshCore-Kanäle eingestellt:

| Kanal | Scope | Abstand | Wofür |
|---|---|---|---|
| `#neanderfunk` | `ffnef` | 10 s | unser eigener Kanal, weitergeleitet nur von Repeatern, die die Region `ffnef` kennen |
| `#nrw` | `de-nw` | 60 s | der Kanal für Nordrhein-Westfalen |

**Der Scope `ffnef` ist Absicht:** So bleibt `#neanderfunk` im MeshCore-Netz eher lokal. Wer im Neanderland einen MeshCore-Repeater betreibt und den Kanal in der eigenen Gegend weitertragen möchte, trägt die
Region dort ein, auf der Kommandozeile des Repeaters (Firmware ab 1.10):

    region put ffnef
    region allowf ffnef
    region save

**Andere Communitys sollten das anpassen.** Ein Kanal mit `#` hat kein Passwort, sein Name ist der Schlüssel. Wer `#neanderfunk` übernimmt, landet also im selben Kanal wie wir, soweit der Funk
reicht. Und mit dem Scope `ffnef` leitet bei euch vermutlich kein Repeater weiter. Nehmt einen eigenen Kanalnamen und eine Region, die die Repeater in eurer Gegend kennen. Fragt dazu am besten die Leute, die sie betreiben.

Kanäle, Namensanfang und Region der Module stehen in der `site.conf`. Das Paket selbst bringt keine Kanäle mit. Ohne eigene Angabe heißen die Module `DE-FF-` und die letzten vier Stellen der Knoten-ID,
und die Region im Modul bleibt, wie sie ist. Außerhalb Deutschlands passt `DE-` nicht, tragt dort auf jeden Fall einen eigenen Namensanfang ein. Ein Beispiel mit erfundenen Namen:

    shoutbox = {
      channels = { '#musterfunk/musterregion/10' },
      companion = { name_prefix = 'MUSTERFUNK-', region = 'musterregion' },
    },

Die Zahl hinten ist der Abstand in Sekunden, ohne sie gelten 60. Kurz sollte er nur in Kanälen sein, die nicht weit reichen.

Auf einem einzelnen Router geht es auch per uci, siehe [Einstellungen](docs/technik.md#einstellungen).

## Abschalten

Je Zeile eine Möglichkeit, danach `uci commit shoutbox` und `/etc/init.d/shoutbox restart`:

| Befehl | Wirkung |
|---|---|
| `uci set shoutbox.main.enabled=0` | Shoutbox auf diesem Router aus |
| `uci set shoutbox.main.send=0` | MeshCore-Kanäle nur lesen |
| `uci set shoutbox.main.usb=0` | USB-Anschluss nicht anfassen, also kein MeshCore |
| `uci set shoutbox.main.domain=0` | kein Domainfunk |
| `uci set shoutbox.companion=companion; uci set shoutbox.companion.provision=0` | Router ändert im Modul nur noch Kanäle, Standort und Uhrzeit |

Alle Einstellungen, auch für die `site.conf`: [docs/technik.md](docs/technik.md#einstellungen). Vieles davon steht auch im Config-Mode auf der Seite "Shoutbox".

## Begriffe

| Begriff | Bedeutung |
|---|---|
| Freifunk | Offene WLAN-Netze, die Ehrenamtliche betreiben |
| Router | Hier immer ein Freifunk-Router mit Gluon, der Firmware vieler Freifunk-Gruppen |
| Mesh-Wolke | Router, die sich vor Ort per WLAN oder Kabel direkt oder über Nachbarn erreichen |
| Domain | Ein Teil des Freifunk-Netzes, meist eine Stadt oder Gegend, mit einer oder vielen Mesh-Wolken |
| Supernode | Server der Freifunk-Gruppe. Verbindet die Wolken einer Domain über Tunnel und führt ins Internet |
| Domainfunk | Der gemeinsame Bereich aller Shoutboxen einer Domain |
| MeshCore | Funknetz für kurze Textnachrichten, unabhängig von Freifunk |
| Companion | MeshCore-Gerät für Menschen, normalerweise mit dem Handy verbunden. Hier steckt es per USB am Router |
| Repeater | MeshCore-Gerät, das Nachrichten anderer weiterleitet |
| Scope, Region | Begrenzt, welche Repeater eine Nachricht weiterleiten. Bei uns zum Beispiel `ffnef` und `de-nw` |

## Mehr

- [Technik](docs/technik.md): Verhalten, Reichweite, Speicherbedarf, Einstellungen, Sendeleistung je Modul, Protokoll des Domainfunks, Umgang mit Text von außen, Tests
- [Einstellungen auf den Supernodes](docs/supernode.md): für Communitys, die das Paket anbieten, mit Beispielen für nftables und `tc`
- Fragen, Hinweise, Bedenken: projekt@neanderfunk.de
