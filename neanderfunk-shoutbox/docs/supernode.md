# Shoutbox: Was auf den Supernodes einzustellen ist

Für alle, die Supernodes betreiben und das Paket in ihrer Community anbieten. Die Beispiele kommen ohne Ansible, Salt oder Chef aus und lassen sich in jedes davon übernehmen.

**Kurz:** Auf jedem Supernode wird TCP-Port 8869 zwischen den Tunneln der Router gesperrt, UDP-Port 8080 bleibt offen.
Das geht mit nftables oder `tc`, mit iptables nicht.

**Voraussetzung ist batman-adv.** In Netzen ohne batman-adv, etwa mit Babel, ist das Paket nicht getestet. Der Domainfunk funktioniert dort nicht: Er findet andere Shoutboxen nur in einem gemeinsamen Layer-2-Netz.

## Wozu?

Die Seite der Shoutbox soll sich nur vor Ort öffnen lassen, also in der eigenen Mesh-Wolke. Steckt am Router ein MeshCore-Modul, kann sonst die ganze Domain über das Internet in die MeshCore-Kanäle schreiben.
Das soll nicht sein: Der Weg vom Handy zum Modul soll kurz bleiben.

Der Router kann nicht erkennen, aus welcher Wolke ein Gerät kommt. Er kennt nur die Domain und lässt alle Adressen daraus zu. Die Grenze zwischen zwei Wolken ist der Supernode.

| Port | Wofür | Auf dem Supernode |
|---|---|---|
| TCP 8869 | die Seite, damit auch MeshCore | **sperren** |
| UDP 8080 | Domainfunk zwischen den Shoutboxen | offen lassen |

Soll auch der Domainfunk aus bleiben, schaltet ihn in der `site.conf` ab (`domain = false`). Dafür braucht es keine Regel.

## Grundsätzlich

1. **Auf allen Supernodes der Domain.** Fehlt die Regel auf einem, ist die Seite über diesen erreichbar.
2. **Dort, wo die Tunnel der Router ankommen.** Zwischen den Supernodes ist nichts nötig, wenn jeder schon am Eingang sperrt.
3. **Nur dieser Port, nur Ziele im privaten IPv6-Netz (ULA, `fd…`).** Sonst trifft es auch Leute, die im Internet etwas auf demselben Port aufrufen.
4. **Nach jedem Neustart wieder laden,** siehe [Dauerhaft laden](#dauerhaft-laden).
5. **Nachprüfen,** von einer anderen Wolke aus, siehe [Prüfen](#prüfen).

### Warum reicht iptables nicht?

Mit batman-adv sind die Pakete zwischen zwei Tunneln verpackt. Der Supernode reicht sie weiter, ohne sie auszupacken. iptables, ip6tables und normale IPv6-Regeln in nftables sehen davon nichts, eine Regel dort bleibt
wirkungslos und ihr Zähler auf 0. ebtables sieht das Paket, bietet aber keine passende Prüfung für den Inhalt.

Die Beispiele schauen deshalb an festen Stellen in das verpackte Paket: Ist es ein normales batman-Paket, steckt IPv6 darin, ist es TCP, geht es an eine ULA und an Port 8869?

**Ihr benutzt sonst iptables?** Dann könnt ihr trotzdem Beispiel 1 oder 3 nehmen. Beide laufen daneben und ändern an euren iptables-Regeln nichts.

## Welches Beispiel passt?

`batctl meshif bat0 interface` zeigt, auf welchen Schnittstellen batman-adv arbeitet. Das entscheidet, nicht die VPN-Software. `bat0`, `br20` und `vpn1` sind hier nur Beispielnamen.

**Erste Wahl ist Beispiel 1,** wenn euer Aufbau dazu passt: Es braucht keine Liste von Schnittstellen und übersteht, dass Tunnel oder Bridges neu angelegt werden.

| So ist der Supernode gebaut | Beispiel |
|---|---|
| batman-adv auf einer Bridge, in der die Tunnel stecken (oft bei Tunneldigger) | [1: nftables an der Bridge](#beispiel-1-nftables-an-der-bridge) |
| batman-adv direkt auf festen Schnittstellen (fastd mit `mode tap`, eine VXLAN-Schnittstelle über WireGuard) | [2: nftables am Tunnel](#beispiel-2-nftables-am-tunnel) |
| batman-adv direkt auf Tunneln, die erst beim Verbinden entstehen (Tunneldigger ohne Bridge, fastd mit `mode multitap`) | [3: tc](#beispiel-3-tc-ohne-nftables) im Verbindungsskript. Oder die Tunnel mit isolierten Ports in eine Bridge legen und Beispiel 1 nehmen |
| kein nftables vorhanden oder gewünscht | [3: tc](#beispiel-3-tc-ohne-nftables) |

**Bei fastd mit `mode tap`** darf `forward yes` nicht gesetzt sein. Damit reicht fastd Pakete selbst weiter. Eine Regel im Kernel hält sie dann nicht auf, auch wenn ihr Zähler steigt.

Für Beispiel 1 und 2 muss der Befehl `nft` da sein. Fehlt er, das Paket `nftables` installieren.

### Beispiel 1: nftables an der Bridge

`/etc/shoutbox.nft`:

```
#!/usr/sbin/nft -f
table bridge shoutbox
delete table bridge shoutbox

table bridge shoutbox {
	chain seite {
		ether type 0x4305 @nh,0,8 0x40 @nh,176,16 0x86dd @nh,240,8 6 @nh,384,8 0xfd @nh,528,16 8869 counter drop
	}
	chain input {
		type filter hook input priority filter; policy accept;
		jump seite
	}
	chain forward {
		type filter hook forward priority filter; policy accept;
		jump seite
	}
}
```

Laden mit `nft -f /etc/shoutbox.nft`. Das geht beliebig oft, die ersten zwei Zeilen räumen die alte Fassung weg. Die Regel gilt für alle Bridges und damit für alle Domains auf dem Supernode.

`input` greift, wenn batman-adv weiterleitet, `forward`, wenn die Bridge das selbst tut. Beide zusammen passen immer.

### Beispiel 2: nftables am Tunnel

Dieselbe Regel, aber an den Schnittstellen selbst. Alle Tunnel gehören in die Liste:

```
#!/usr/sbin/nft -f
table netdev shoutbox
delete table netdev shoutbox

table netdev shoutbox {
	chain seite {
		type filter hook ingress devices = { "vpn1", "vpn2" } priority filter; policy accept;
		ether type 0x4305 @nh,0,8 0x40 @nh,176,16 0x86dd @nh,240,8 6 @nh,384,8 0xfd @nh,528,16 8869 counter drop
	}
}
```

Auf älteren Kerneln müssen beim Laden alle Schnittstellen schon da sein. Fehlt eine, wird die ganze Regel nicht geladen. Verschwindet eine Schnittstelle, fällt sie ohne Meldung aus der Liste. Wird sie neu angelegt,
die Regel neu laden. So war es im Test mit Kernel 6.12.

### Beispiel 3: tc, ohne nftables

`tc` gehört zu iproute2 und ist fast immer da. Im Zweifel ruft ihr das Skript mit allen Tunneln auf:

```
#!/bin/sh
# Aufruf: shoutbox-sperre.sh vpn1 [weitere Schnittstellen]
for dev in "$@"; do
	tc qdisc add dev "$dev" clsact 2>/dev/null
	tc filter del dev "$dev" ingress prio 8869 2>/dev/null
	tc filter add dev "$dev" ingress protocol 0x4305 prio 8869 u32 \
		match u8 0x40 0xff at 0 \
		match u16 0x86dd 0xffff at 22 \
		match u8 6 0xff at 30 \
		match u8 0xfd 0xff at 48 \
		match u16 8869 0xffff at 66 \
		action drop
done
```

Stecken die Tunnel in einer Bridge, die selbst nichts zwischen ihnen weiterleitet, genügt einmal die Bridge. Das ist so, wenn alle Ports isoliert sind (`bridge -d link show` zeigt `isolated on`)
oder ebtables das Weiterleiten verbietet.

Die Regel verschwindet mit der Schnittstelle. Wird ein Tunnel oder die Bridge neu angelegt, das Skript wieder aufrufen, am besten aus dem Skript, das der VPN-Dienst beim Verbinden startet.

## Dauerhaft laden

**Lädt euer Server seine Firewall über `nftables.service`,** nehmt die Regel aus Beispiel 1 oder 2 am besten in `/etc/nftables.conf` auf. Die Fassung von Debian und Ubuntu beginnt mit `flush ruleset`, und schon
`systemctl stop`, `restart` oder `reload nftables` löscht alle Tabellen, auch fremde. Eine eigene Unit steht danach weiter auf "active", obwohl die Regel weg ist.

Sonst mit einer eigenen Unit, zum Beispiel `/etc/systemd/system/shoutbox-sperre.service` für Beispiel 1:

```
[Unit]
Description=Seite der Shoutbox nicht zwischen den Tunneln
After=nftables.service
PartOf=nftables.service
# euer VPN-Dienst, damit die Seite beim Booten nicht kurz offen ist:
Before=tunneldigger.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/sbin/nft -f /etc/shoutbox.nft
ExecStop=-/usr/sbin/nft delete table bridge shoutbox

[Install]
WantedBy=multi-user.target
```

Danach `systemctl daemon-reload` und `systemctl enable --now shoutbox-sperre`. `PartOf` lädt die Regel nach `systemctl restart nftables` neu, nach einem `reload` oder nach `stop` und `start` nicht.
Dann hilft `systemctl restart shoutbox-sperre`.

Für Beispiel 2 und 3 passt ihr `ExecStart` und `ExecStop` an. Dort muss die Unit nach dem Dienst starten, der die Schnittstellen anlegt, also `After=` statt `Before=`.

### Ansible, Salt, Chef, Puppet

Für alle ist es dieselbe Aufgabe:

1. Regeldatei ablegen.
2. Unit ablegen und einschalten.
3. Bei geänderter Regeldatei die Unit neu starten. Tunnel und VPN-Dienst bleiben dabei unberührt.
4. Auf alle Supernodes der Domain verteilen, am besten einen nach dem anderen.
5. Prüfen, ob die Regel wirklich geladen ist, nicht nur, ob die Datei da liegt.

## Prüfen

Ihr braucht einen Router mit Shoutbox und ein Gerät in einer **anderen** Wolke derselben Domain. Die Adresse zeigt die Hilfe auf der Seite der Shoutbox.

Aus der anderen Wolke, in dieser Reihenfolge:

    curl -g -m 5 'http://[fd…]/'
    curl -g -m 5 'http://[fd…]:8869/'

1. **Die erste Adresse ist die Statusseite des Routers und muss kommen.** Sonst ist der Router gar nicht erreichbar, und der Test sagt nichts aus.
2. **Die zweite ist die Shoutbox und muss in eine Zeitüberschreitung laufen.** Zugleich steigt auf einem Supernode der Zähler der Regel. Kommt die Seite, fehlt die Regel auf einem Supernode, oder es ist das falsche Beispiel.
3. **Domainfunk:** Eine Nachricht dort kommt weiter in der anderen Wolke an.
4. **Aus der eigenen Wolke** öffnet sich die Shoutbox wie immer.

Den Zähler zeigt `nft list table bridge shoutbox`, bei Beispiel 2 `nft list table netdev shoutbox`, bei `tc` `tc -s filter show dev vpn1 ingress`. Bleibt er auf allen Supernodes auf 0, läuft der Verkehr an der Regel vorbei.

Testet nicht direkt nach mehreren Neustarts eines Supernodes. Die Router erreichen sich dann manchmal eine Weile gar nicht, und der Zähler bleibt auch deshalb auf 0.

## Zurücknehmen

    systemctl disable --now shoutbox-sperre

Ohne Unit: `nft delete table bridge shoutbox`, bei `tc` je Schnittstelle `tc filter del dev vpn1 ingress prio 8869`.

## Grenzen

- **Kein Schutz gegen Absicht.** Die Regel hält normale Browser ab. Wer es darauf anlegt, kommt an ihr vorbei.
- **Vor Ort kann sie zu viel sperren.** Wählt batman-adv zwischen zwei benachbarten Routern den Weg über den Tunnel, ist die Seite auch dort zu.
  Sind die Ports der Bridge nicht isoliert, passiert das eher: Die Router sehen sich dann über die Tunnel als direkte Nachbarn. Im Test war die Seite so auch zwischen zwei per Kabel verbundenen Routern zu, mit isolierten
  Ports nicht. Verbietet stattdessen ebtables das Weiterleiten in der Bridge (`FORWARD` auf `DROP`), blieb sie in der eigenen Wolke im Test ebenfalls offen.
- **Der Port muss passen.** Ändert ihr `port` in der `site.conf`, muss er auch in der Regel stehen. Vor Paketversion 3 lag die Seite auf TCP 8080, dort greift die Regel nicht.
- **Die Regel hängt am Paketformat von batman-adv** (Version 15 des Protokolls). Nach einem größeren Update noch einmal prüfen.

## Was getestet ist

In einer virtuellen Maschine mit batman-adv 2024.2 und Kernel 6.12: drei Router in zwei Wolken, die Tunnel in einer Bridge mit und ohne isolierte Ports und direkt an batman-adv. Die Tunnel waren virtuelle Kabel, kein echter
VPN-Dienst. In jedem passenden Aufbau war TCP 8869 zwischen den Wolken zu. Port 80, der Domainfunk und TCP 8869 an eine öffentliche Adresse gingen weiter. Die Unit ist mit Beispiel 1 über einen Neustart geprüft.
