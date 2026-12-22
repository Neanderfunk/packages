#!/bin/sh
# Deadman-Watchdog fuer micrond selbst.
#
# Jeder andere Check dieses Pakets laeuft aus micrond. Stirbt micrond (Absturz,
# OOM-Kill oder angehalten und nie wieder gestartet), wuerde auf dem Knoten
# nichts mehr das bemerken oder ihn je wieder rebooten. Das hier schliesst
# diese Luecke:
#
# micrond startet dieses Skript alle hotfix.settings.watchdog_interval_min
# Minuten. Jede neue Instanz loest ihre Vorgaengerin ab, indem sie ihre eigene
# pid in die pid-Datei schreibt; die Vorgaengerin sieht das in ihrem naechsten
# Zeitabschnitt und beendet sich. Eine Instanz, die *nicht* binnen des
# Dreifachen dieses Intervalls abgeloest wird, schliesst daraus, dass kein
# micrond mehr Jobs startet, und rebootet den Knoten.
#
# Zum Fall, fuer den es das gibt, gehoert Speichermangel, und dann kann der
# Start eines weiteren Prozesses (sleep, date) scheitern. ash bricht das
# Skript dabei ab, statt weiterzumachen; der EXIT-Trap (wd_onexit) startet
# den Knoten dann neu, nur mit Builtins und ueber /proc/sysrq-trigger
# ('s' = Emergency Sync, 'b' = sofort rebooten).
#
# Der Autoupdater haelt micrond berechtigt an, waehrend er laedt und flasht
# (siehe /usr/lib/autoupdater/download.d/10gluon-autoupdater). Das darf nie
# fuer einen toten micrond gehalten werden; die Hooks dieses Pakets in
# download.d/upgrade.d/abort.d hinterlassen deshalb Marker, und dieser
# Watchdog liest sie:
#   /tmp/hotfix.autoupdater-running   Uptime (s), zu der der Download begann
#   /tmp/hotfix.autoupdater-flashing  direkt bevor sysupgrade den Flash schreibt
# Waehrend des Flashens rebootet er nie: Einen Flash-Schreibvorgang zu
# unterbrechen, macht aus dem Knoten einen Brick. Waehrend des Downloads
# rebootet er erst, wenn der Run hotfix.settings.autoupdater_stale_min
# Minuten ueberschritten hat, denn dann kommt der Updater nicht mehr voran.

. /lib/gluon/neanderfunk-hotfix/common.sh

PIDFILE=/tmp/hotfix.watchdog.pid

# Abgeschaltet: trotzdem die eigene pid eintragen, bevor wir gehen. Sonst sieht
# eine Instanz, die vor dem Abschalten zur Laufzeit (uci set ...disabled=1)
# gestartet wurde, weiter ihre eigene pid, haelt micrond nach der deadline fuer
# tot und startet neu - ausgerechnet das Abschalten loeste so einen Reboot aus
# (WR3000H am Testplatz, 16.10.2026; Backport aus v2025.1.x bf0f1c2). Ein Wort
# wie "disabled" statt der pid reicht nicht: die Schleife unten haelt
# nicht-numerischen Inhalt fuer die eigene pid und wacht weiter.
if check_disabled watchdog ; then
	echo $$ > "$PIDFILE" 2>/dev/null
	exit 0
fi
RUNMARK=/tmp/hotfix.autoupdater-running
FLASHMARK=/tmp/hotfix.autoupdater-flashing

# Konfiguration einmal vorab lesen, solange Forken noch kein Problem ist
interval="$(uci -q get hotfix.settings.watchdog_interval_min)"
case "$interval" in ''|*[!0-9]*) interval=5 ;; esac

# Die Deadline darf nie kuerzer sein als die Periode, mit der micrond dieses
# Skript tatsaechlich startet. Sonst kann keine Abloesung rechtzeitig kommen,
# und der Watchdog wuerde einen gesunden Knoten immer wieder rebooten. Die
# Periode wird deshalb aus dem Cron-Eintrag gelesen, statt darauf zu
# vertrauen, dass beide von Hand gleich gehalten werden, und nie
# unterschritten.
# "*/5" wie "3-59/5": der Schritt hinter dem Schraegstrich ist die Periode.
cron_min="$(sed -n 's#^[0-9*][0-9-]*/\([0-9][0-9]*\) .*watchdog\.sh.*#\1#p' /usr/lib/micron.d/hotfix 2>/dev/null | head -1)"
case "$cron_min" in ''|*[!0-9]*) cron_min=5 ;; esac
[ "$interval" -lt "$cron_min" ] && interval="$cron_min"
stale="$(uci -q get hotfix.settings.autoupdater_stale_min)"
case "$stale" in ''|*[!0-9]*) stale=300 ;; esac

# Auch der Deckel des Reboot-Logs wird hier aufgeloest, solange forken noch
# geht - nf_reboot_log fragt danach kein uci mehr. Siehe
# /lib/gluon/neanderfunk/reboot.sh.
nf_reboot_log_preload

deadline=$((interval * 3 * 60))
stale_s=$((stale * 60))

# Die Vorgaengerin abloesen, indem die pid-Datei uebernommen wird: Sie merkt in
# ihrem naechsten Zeitabschnitt, dass die Datei nicht mehr sie nennt, und
# beendet sich selbst.
#
# Frueher wurde die Vorgaengerin per `kill` beendet. Das ging, kostete aber bei
# jedem Run zwei Dinge: Die beendete Shell starb an SIGTERM, also loggte
# micrond "Terminated" auf daemon.err, 288 Zeilen am Tag je Knoten, mit
# Fehler-Prioritaet, fuer einen voellig normalen Vorgang. Und das `sleep`, in
# dem sie sass, ueberlebte seine Shell, so sammelten sich drei verwaiste
# `sleep 900` an (Deadline 900 s, alle 300 s gestartet). Beides an den
# Testknoten gemessen.
#
# Jetzt muss nichts mehr irgendetwas beenden. Das Skript selbst aendert sich
# nur mit einem sysupgrade, und das rebootet den Knoten; es gibt also keinen
# Fall, in dem noch eine Instanz einer aelteren Fassung ohne Zeitabschnitte
# laeuft, wenn diese startet.
echo $$ > "$PIDFILE"

# Ende ohne bye=1 heisst: Ein fork ist gescheitert (siehe oben). Ein Signal
# (sysupgrade, upgrade.d) beendet die Shell, ohne dass dieser Trap laeuft.
# In den ersten 10 Minuten nach dem Boot nur beenden, damit ein Knoten mit
# dauerhaft zu wenig RAM nicht im Minutentakt neu startet; micrond startet
# den naechsten Watchdog.
bye='' why=''
wd_onexit() {
	[ -n "$bye" ] && return 0
	NF_REBOOT_NOFORK=1
	read now _ < /proc/uptime
	[ "${now%.*}" -ge 600 ] || return 0
	reboot_now "${why:+$why, }could not fork, out of memory"
}
NF_REBOOT_OWNTRAP=1
trap wd_onexit EXIT

reboot_now() {
	# Niemals in einen laufenden Flash-Vorgang hinein rebooten - unabhaengig
	# davon, aus welchem Zweig der Aufruf kommt. Der Test steht hier und nicht
	# nur an den Aufrufstellen weiter unten, weil genau das der Fehler war: der
	# Zweig fuer das fehlgeschlagene sleep sprang an der Marker-Pruefung der
	# Schleife vorbei und rebootete hart mitten im sysupgrade.
	[ -f "$FLASHMARK" ] && return 1
	why="$1"

	# so gut es geht, weiter ohne Fork: /dev/kmsg erscheint in logread
	echo "neanderfunk-hotfix: [watchdog] $1, rebooting via sysrq" > /dev/kmsg 2>/dev/null

	# Und in das Log, das den Neustart ueberlebt. Der Ringpuffer tut es nicht,
	# und ausgerechnet dieser Reboot ist der, den hinterher niemand erklaeren
	# kann: er geht ueber /dev/kmsg, taucht im weitergeleiteten Syslog also
	# unter Umstaenden gar nicht auf.
	#
	# Der einzige fork darin ist date. Scheitert er, landen wir ueber den Trap
	# noch einmal hier, dann mit der Uptime statt der Uhrzeit.
	nf_reboot_log "[watchdog] $1"

	# Und dann die Zeile auch tatsaechlich auf den Flash bringen, BEVOR das 'b'
	# kommt. Hier stand vorher 's' und unmittelbar danach 'b' - das hat die
	# Zeile mit hoher Wahrscheinlichkeit nicht mehr gerettet: emergency_sync()
	# haengt die Arbeit nur als work item ein und kehrt sofort zurueck, und
	# unter Speichermangel faellt sie ganz aus, weil das work item per
	# kmalloc(GFP_ATOMIC) geholt wird. nf_reboot_flush stoesst zusaetzlich ein
	# sync im Hintergrund an (das uns nicht aufhalten kann) und wartet.
	nf_reboot_flush

	echo b > /proc/sysrq-trigger 2>/dev/null

	# Nur erreicht, wenn sysrq nicht zur Verfuegung steht. Ohne fork war das
	# alles, was geht. Sonst der regulaere
	# Weg, und falls auch der haengenbleibt, noch einmal sysrq - im
	# Hintergrund gestartet, sonst klebt die Shell mit im Syscall fest.
	[ -n "$NF_REBOOT_NOFORK" ] && return 1
	reboot -f &
	nf_reboot_escalate
}

# Die Deadline wird in Zeitabschnitten abgewartet, damit eine Abloesung
# zwischendurch bemerkt wird. 30 Sekunden sind kurz genug, dass eine
# abgeloeste Instanz bald verschwindet, und lang genug, um nicht ins Gewicht zu
# fallen: ein Fork von `sleep` je Abschnitt, und `read` ist ein Builtin.
slice=30
[ "$deadline" -lt "$slice" ] && slice="$deadline"
waited=0

while : ; do
	sleep "$slice"
	rc=$?
	if [ "$rc" -ne 0 ] ; then
		if [ "$rc" -gt 128 ] ; then
			# Ein Signal hat das sleep beendet - Exitcode 128 + Signalnummer,
			# bei TERM also 143. Das ist KEIN Speichermangel, sondern jemand
			# baut das System ab: sysupgrade schickt beim Abbau erst TERM und
			# dann KILL an alle verbliebenen Prozesse.
			#
			# Hier zu rebooten hiess, mitten in einen Flash-Vorgang zu
			# rebooten. Gemeldet am 2026-09-09: vier
			# von fuenf ERX-Migrationslaeufen wurden so abgebrochen, das Geraet
			# stand danach mit neuem Kernel auf altem Rootfs. Wer uns TERM
			# schickt, weiss in aller Regel, was er tut - also aussteigen.
			# micrond startet den Watchdog beim naechsten Tick ohnehin neu.
			echo "neanderfunk-hotfix: [watchdog] sleep ended by signal (rc=$rc), system is being torn down - exiting without reboot" > /dev/kmsg 2>/dev/null
			bye=1
			exit 0
		fi
		# rc ungleich 0, aber nicht ueber 128: Der fork ging, sleep liess sich
		# aber nicht ausfuehren. Laenger zu warten hilft dagegen nicht. (Ein
		# gescheiterter fork kommt hier nicht an, siehe wd_onexit.)
		reboot_now "sleep failed (rc=$rc)"
	fi

	# Hat eine neuere Instanz uebernommen? Zaehlt nur, wenn eine lesbare
	# pid-Datei jemand anderen nennt. Eine unlesbare oder leere (etwa bei
	# vollem /tmp) heisst: weiter wachen, statt den Watchdog still zu
	# entschaerfen. Mehrere wachende Instanzen gleichzeitig schaden nicht,
	# keine schon.
	if read cur 2>/dev/null < "$PIDFILE" ; then
		case "$cur" in
			''|*[!0-9]*) cur=$$ ;;
		esac
	else
		cur=$$
	fi
	[ "$cur" = "$$" ] || { bye=1 ; exit 0 ; }

	waited=$((waited + slice))
	[ "$waited" -lt "$deadline" ] && continue
	waited=0

	# noch da: niemand hat uns abgeloest, also startet micrond keine Jobs mehr

	# nie einen Flash-Schreibvorgang unterbrechen
	[ -f "$FLASHMARK" ] && continue

	if [ -f "$RUNMARK" ] ; then
		read started < "$RUNMARK"
		read now rest < /proc/uptime
		now=${now%.*}
		case "$started" in ''|*[!0-9]*) started=$now ;; esac
		case "$now" in ''|*[!0-9]*) now=$started ;; esac
		# Updater noch in seinem Rahmen: weiter wachen, nicht rebooten
		[ $((now - started)) -lt "$stale_s" ] && continue
		reboot_now "autoupdater stuck for more than ${stale} min"
		# reboot_now kehrt nur zurueck, wenn weder sysrq noch /sbin/reboot
		# ging (etwa kein Speicher mehr fuer einen Fork). Dann an der naechsten
		# Deadline neu versuchen, statt in den Zweig darunter durchzufallen und
		# einen falschen Grund zu loggen.
		continue
	fi

	reboot_now "no micrond for more than $((deadline / 60)) min"
done
