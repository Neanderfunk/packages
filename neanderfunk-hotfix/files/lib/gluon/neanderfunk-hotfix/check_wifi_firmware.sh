#!/bin/sh
# Eine abgestuerzte mt76-WLAN-Firmware erkennen und rebooten.
#
# /sys/kernel/debug/ieee80211/phy*/mt76/rf_regval ist ein Register-Fenster
# in die laufende WLAN-Firmware. Solange die Firmware lebt, liefert Lesen
# einen Wert. Ist sie abgestuerzt, ist die Datei noch da, aber das Lesen
# schlaegt fehl: Der Treiber erreicht den Chip nicht mehr. "Da, aber nicht
# lesbar" ist damit ungefaehr der direkteste Crash-Detektor, den wir haben;
# es gibt keine Selbstheilung und kein Mittel ausser einem Reboot (die
# Firmware wird beim Probe des Moduls geladen, `wifi down; wifi up` laedt
# sie also nicht neu).
#
# Portiert von ffac-mt7915-hotfix aus community-packages, das wir weglassen
# koennen, sobald das hier ausgeliefert ist. Unterschiede zum Original:
#
#   * Das Original expandierte phy* zweimal, unabhaengig: einmal in `ls`,
#     einmal in `cat`. Auf einem Geraet, wo ein phy die Datei hat und ein
#     anderes nicht, klappt `ls`, `cat` scheitert, und der Knoten rebootet
#     wegen einer Datei, die es nie gab. Hier wird jedes phy einzeln
#     angesehen und nur ein phy gelesen, dessen Datei existiert.
#   * Uptime-Limits wie bei allen anderen Checks hier. Das Original hatte
#     gar keine, es konnte zwei Minuten nach dem Boot rebooten, waehrend die
#     Firmware noch hochkam.
#   * Zwei Strikes vor dem Handeln, ein einzelnes gescheitertes Lesen
#     rebootet also nicht.
#   * Der Autoupdater-Guard nutzt die Marker, die unsere eigenen
#     Autoupdater-Hooks schreiben. Das Original nutzte
#     /tmp/autoupdate.lock, das niemand anlegt.
#   * Pro Knoten abschaltbar wie der Rest:
#     uci set hotfix.wifi_firmware.disabled=1
#
# Absichtlich NICHT in acts_immediately(): Ein Knoten, der seit Tagen laeuft
# (der Normalfall), wird etwa sechs Minuten nach dem Tod der Firmware
# rebootet, das ist schnell genug. Nur in der ersten Stunde nach einem Boot
# wird der Reboot zurueckgehalten, und genau das ist das Fenster, in dem ein
# wirklich kaputter Chip den Knoten sonst alle paar Minuten in einen
# Boot-Loop schicken wuerde. Zurueckgehalten wird der schlimmste Fall ein
# Reboot pro Stunde, und der Befund steht die ganze Zeit im Log. Ein Knoten,
# der trotzdem sofort reagieren soll:
#     uci set hotfix.wifi_firmware.immediate='1' ; uci commit hotfix
#
# Trotz des Namens des Originals nicht mt7915-spezifisch: Der debugfs-Pfad
# ist mt76-generisch. Auf Chips, die rf_regval nicht exportieren (mt7603e,
# mt76x2e auf einem Xiaomi 4A Gigabit), passt nichts, und der Check tut
# nichts. Deshalb war der `ls`-Guard des Originals auch das Einzige, was
# dieses Geraet davon abhielt, sich alle zwei Minuten selbst zu rebooten.

HOTFIX_TAG='neanderfunk-hotfix'
. /lib/gluon/neanderfunk-hotfix/common.sh

CHECK='wifi_firmware'
MARKER="/tmp/hotfix.$CHECK"

check_disabled "$CHECK" && exit 0

# Unter hotfix.settings.check_uptime_min laeuft nichts: Direkt nach einem
# Boot ist die Firmware vielleicht noch nicht fertig geladen, und das ist
# der Check, der das nicht als Crash missdeuten darf.
checks_ok || exit 0

# Nur eine Instanz, gleiches Muster wie healthcheck.sh. Ein Lesen, das
# haengt statt zu scheitern, liesse sonst Laeufe sich stapeln und einen Fehler
# mehrfach zaehlen.
if command -v flock >/dev/null 2>&1 ; then
	exec 200<"$0"
	if ! flock -n 200 ; then
		exit 0
	fi
fi

dead=''
for regval in /sys/kernel/debug/ieee80211/phy*/mt76/rf_regval ; do
	# ohne Treffer bleibt das Muster unexpandiert, und debugfs muss nicht
	# gemountet sein
	[ -e "$regval" ] || continue
	phy="${regval#/sys/kernel/debug/ieee80211/}"
	phy="${phy%%/*}"
	if ! cat "$regval" > /dev/null 2>&1 ; then
		dead="${dead:+$dead }$phy"
	fi
done

if [ -z "$dead" ] ; then
	unstrike "$MARKER"
	exit 0
fi

n="$(strike "$MARKER")"
if [ "$n" -lt 2 ] ; then
	logger -s -t "$HOTFIX_TAG" -p 5 "[$CHECK] $dead: firmware register read failed (strike $n of 2)"
	exit 0
fi

unstrike "$MARKER"
now_reboot "[$CHECK] $dead: wifi firmware crashed, register read failed twice"
