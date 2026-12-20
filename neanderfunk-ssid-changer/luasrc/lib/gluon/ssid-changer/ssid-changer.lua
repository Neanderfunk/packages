#!/usr/bin/lua

local uci = require('simple-uci').cursor()

-- uci-Booleans wie get_bool in OpenWrts Shell (1/true/yes/on/enabled und
-- 0/false/no/off/disabled); get_bool von simple-uci kennt nur "1".
local function uci_is(value, ...)
	local v = uci:get(...)
	if value then
		return v == '1' or v == 'true' or v == 'yes' or v == 'on' or v == 'enabled'
	end
	return v == '0' or v == 'false' or v == 'no' or v == 'off' or v == 'disabled'
end

-- Safety check functions
local function log_debug(...)
	if uci_is(true, 'ssid-changer', 'settings', 'debug_log_enabled') then
		os.execute('logger -t "neanderfunk-ssid-changer" -p debug "' .. table.concat({...}, ' ') .. '"')
	end
end

local function log(...)
	os.execute('logger -t "neanderfunk-ssid-changer" "' .. table.concat({...}, ' ') .. '"')
end

local function safety_exit(message)
	log_debug(message .. ", exiting with error code 2")
	os.exit(2)
end

-- Check if the script is enabled
if uci_is(false, 'ssid-changer', 'settings', 'enabled') then
	os.exit(0)  -- Exit silently if the script is disabled
end

-- Check for autoupdater running
--
-- Hier stand "pgrep -f autoupdater", und das war die einzige Stelle im Feed,
-- die wirklich anfaellig war: "-f" durchsucht die Kommandozeile, findet also
-- jeden fremden Prozess, der das Wort fuehrt - am Knoten gemessen drei PIDs,
-- von denen keine der Autoupdater war, darunter ein Skript, das seinerseits
-- nur danach suchte. Der Check haette dann dauerhaft "laeuft" gemeldet und
-- den ssid-changer stillgelegt.
--
-- nf-pgrep vergleicht stattdessen den Prozessnamen exakt und blendet die
-- eigene Prozesskette aus; die Kunstgriffe, die hier frueher noetig waren
-- (ein einzelnes einfaches Kommando, damit busybox' "sh -c" es exec't statt
-- zu forken), entfallen damit.
--
-- os.execute liefert unter Lua 5.1 den rohen wait-Status; 0 heisst, nf-pgrep
-- hat etwas gefunden.
local function is_autoupdater_running()
	return os.execute('nf-pgrep -q autoupdater') == 0
end

if is_autoupdater_running() then
	safety_exit('autoupdater running')
end

-- Read uptime
local function get_uptime()
	local file = io.open('/proc/uptime', 'r')
	local uptime = file:read("*n")  -- Read only the first number (uptime in seconds)
	file:close()
	return uptime
end

local uptime = get_uptime()
local uptime_minutes = math.floor(uptime / 60)
local monitor_duration = tonumber(uci:get('ssid-changer', 'settings', 'switch_timeframe') or 30)
-- Das "or 30" oben faengt nur einen FEHLENDEN Wert. Steht dort etwas
-- Unnumerisches, ist monitor_duration nil und das Modulo unten wirft; eine 0
-- ergibt in Lua 5.1 ein nan, mit dem alle folgenden Vergleiche still
-- fehlschlagen.
if not monitor_duration or monitor_duration < 1 then
	monitor_duration = 30
end
local is_switch_time = uptime_minutes % monitor_duration

if uptime < 60 then
	safety_exit('uptime less than one minute')
end

-- Check for hostapd processes
local function has_hostapd_processes()
	local handle = io.popen('find /var/run -name "hostapd-*.conf" | wc -l')
	local result = handle:read("*a")
	handle:close()
	return tonumber(result) > 0
end

if not has_hostapd_processes() then
	safety_exit('no hostapd-*')
end

-- Generate the offline SSID
local function calculate_offline_ssid()
	local prefix = uci:get('ssid-changer', 'settings', 'prefix') or 'FF_Offline_'
	local settings_suffix = uci:get('ssid-changer', 'settings', 'suffix') or 'nodename'
	local suffix

	if settings_suffix == 'nodename' then
		suffix = io.popen('uname -n'):read("*a"):gsub("%s+", "")
		if #suffix > (30 - #prefix) then
			local max_suffix_length = math.floor((28 - #prefix) / 2)
			local suffix_first_chars = suffix:sub(1, max_suffix_length)
			local suffix_last_chars = suffix:sub(-max_suffix_length)
			suffix = suffix_first_chars .. '...' .. suffix_last_chars
		end
	elseif settings_suffix == 'mac' then
		suffix = io.popen('uci -q get network.bat0.macaddr | sed "s/://g"'):read("*a"):gsub("%s+", "")
	else
		suffix = ''
	end

	return prefix .. suffix
end

local offline_ssid = calculate_offline_ssid()

-- Buchfuehrung in /tmp, also nur bis zum naechsten Boot. Die Namen der drei
-- aelteren Dateien fuehren in die Irre, deshalb hier, was sie wirklich enthalten:
--
--   ssid-changer-count           KEINE Summe. Minuten, die im laufenden Fenster
--                                (switch_timeframe) als offline galten; an jeder
--                                Fenstergrenze auf 0 oder 1 gesetzt, mit Gateway
--                                sofort 0. Bei switch_timeframe=2 also 0..2.
--   ssid-changer-gwofflinecount  KEIN Ereigniszaehler, sondern die Entprellung:
--                                Minuten in Folge ohne Gateway, bis
--                                gwofflinemaxcount; erst danach gilt der Knoten
--                                als offline. Steht nach dem gezaehlten Ausfall
--                                auf gwofflinemaxcount + 1, mit Gateway sofort 0.
--   ssid-changer-offline         0/1: galt der Knoten am letzten Fensterwechsel
--                                als offline. Nur Diagnose, sagt nicht, ob die
--                                Offline-SSID tatsaechlich geschaltet hat.
--
-- Die beiden echten Zaehler seit dem Boot, fuer die Statusseite:
--
--   ssid-changer-offline-switches  wie oft die Offline-SSID geschaltet wurde
--   ssid-changer-gateway-losses    wie oft das Gateway verloren ging - nach der
--                                  Entprellung, ein kurzer Wackler zaehlt nicht
local tmp = '/tmp/ssid-changer-count'
local tmp_state = '/tmp/ssid-changer-offline'
local tmp_gwoffstate = '/tmp/ssid-changer-gwofflinecount'
local tmp_switches = '/tmp/ssid-changer-offline-switches'
local tmp_gwlosses = '/tmp/ssid-changer-gateway-losses'
local gwoffmaxcount = tonumber(uci:get('ssid-changer', 'settings', 'gwofflinemaxcount') or 3)
local off_count = 0
-- Muss hier stehen, nicht erst in der Zuweisung unten. gwoffcount war eine
-- implizite globale Variable und wurde nur im if-Zweig gesetzt - beim ersten
-- Lauf nach einem Boot existiert /tmp/ssid-changer-gwofflinecount aber noch
-- nicht, der else-Zweig legt sie an und laesst gwoffcount auf nil. Kommt dann
-- noch dazu, dass has_default_gw4() falsch ist (also genau die Lage, fuer die
-- dieses Skript da ist), stirbt es an
--   ssid-changer.lua:NNN: attempt to compare number with nil
-- und schaltet gar nichts. Am Knoten im Feld beobachtet, 2026-09-06.
local gwoffcount = 0
local file = io.open(tmp, 'r')

-- tmp_state ist jetzt nur noch Diagnose ("galt der Knoten an der letzten
-- Fenstergrenze als offline?", praktisch bei Meldungen ueber haengende
-- SSIDs). Absichtlich fuer keine Entscheidung zurueckgelesen: siehe
-- offline_ssid_is_configured().
local state_file = io.open(tmp_state, 'r')
local gwoffstate_file = io.open(tmp_gwoffstate, 'r')

if state_file then
	state_file:close()
else
	state_file = io.open(tmp_state, 'w')
	state_file:write("0")
	state_file:close()
end

if file then
	off_count = tonumber(file:read("*a")) or 0
	file:close()
else
	file = io.open(tmp, 'w')
	file:write("0")
	file:close()
end

if gwoffstate_file then
	gwoffcount = tonumber(gwoffstate_file:read("*a")) or 0
	gwoffstate_file:close()
else
	gwoffstate_file = io.open(tmp_gwoffstate, 'w')
	gwoffstate_file:write("0")
	gwoffstate_file:close()
end

-- Die Zaehler seit dem Boot gleich mit 0 anlegen: die Statusseite erkennt an
-- ihrem Vorhandensein, dass dieses Paket sie fuehrt, und zeigt dann "0" statt
-- gar nichts.
for _, path in ipairs({ tmp_switches, tmp_gwlosses }) do
	local f = io.open(path, 'r')
	if f then
		f:close()
	else
		f = io.open(path, 'w')
		if f then
			f:write("0")
			f:close()
		end
	end
end

-- Zaehlt einen Vorfall hoch. Ueber eine Nebendatei und os.rename statt direkt:
-- io.open(..., 'w') kuerzt die Datei sofort, ein Abbruch vor dem Schreiben
-- liesse sie leer zurueck (siehe offline_ssid_is_configured weiter unten) - bei
-- einem Zaehler, der seit dem Boot summiert, waere das ein stiller Verlust.
local function count_event(path)
	local n = 0
	local f = io.open(path, 'r')
	if f then
		n = tonumber(f:read("*a")) or 0
		f:close()
	end
	f = io.open(path .. '.tmp', 'w')
	if not f then
		return
	end
	f:write(tostring(n + 1))
	f:close()
	os.rename(path .. '.tmp', path)
end

-- Gemeinsame Sperre fuer WLAN-Eingriffe, dieselbe Datei wie in
-- neanderfunk-hotfix und -linkcheck. Auf einem Knoten koennen
-- sieben Stellen das WLAN anfassen, dieses Skript als einziges jede Minute.
-- Laeuft gerade ein Neustart, wird nicht dazwischengefunkt.
--
-- os.execute liefert unter Lua 5.1 den rohen wait-Status; 0 heisst Erfolg.
-- flock gibt 1 zurueck, wenn die Sperre belegt ist.
local function wifi_reconf()
	local rc = os.execute("flock -n /var/lock/neanderfunk-wifi.lock -c 'wifi reconf'")
	if type(rc) == 'number' and rc ~= 0 then
		return false
	end
	return rc ~= false
end

local function calculate_tq_limit()
	local tq_limit_max = tonumber(uci:get('ssid-changer', 'settings', 'tq_limit_max') or 45)
	local tq_limit_min = tonumber(uci:get('ssid-changer', 'settings', 'tq_limit_min') or 35)
	local gateway_tq

	-- Das awk-Programm MUSS einfach gequotet sein. Vorher stand es in doppelten
	-- Anführungszeichen, also expandierte die Shell das $2 zu leer, awk bekam
	-- "{print }" und gab damit die ganze Zeile aus statt des TQ-Werts:
	--
	--   [*02:ca:ff:ee:21:03(255)02:ca:ff:ee:21:03[mesh-vpn]:1024.0/1024.0MBit]
	--
	-- tonumber() darauf ist nil, calculate_tq_limit() lief also bei jedem Aufruf
	-- in den Rückfall unten und lieferte immer 'online'. Die TQ-Schwelle war
	-- damit wirkungslos, obwohl tq_limit_enabled=1 auf den Knoten gesetzt ist.
	-- An zwei Geräten gemessen; mit einfachen Anführungszeichen kommt 255.
	local handle = io.popen([[batctl gwl -H | grep -e "^ *\*" | awk -F'[()]' '{print $2}' | tr -d " "]])
	gateway_tq = tonumber(handle:read("*a"))
	handle:close()

	if not gateway_tq then
		-- Hierher kommen wir nur, wenn has_default_gw4() wahr war, ein
		-- Gateway gibt es also. batctl hat nur gerade keine parsbare TQ fuer das
		-- gewaehlte gemeldet (etwa waehrend sich die Gateway-Wahl nach einem
		-- Reconnect noch sortiert). Hier NICHT das Skript beenden: Das
		-- ueberspruenge den Weg "zurueck zur normalen SSID" unten und hielte einen
		-- wieder erholten Knoten auf der Offline-SSID. Stattdessen auf das
		-- zurueckfallen, was der Weg ohne tq_limit bei vorhandenem Gateway sagen
		-- wuerde.
		log('no parsable gateway TQ, falling back to online for this run')
		return 'online'
	end
	local is_online

	if gateway_tq >= tq_limit_max then
		is_online = true
	elseif gateway_tq < tq_limit_min then
		is_online = false
	else
		-- in the middle part we consider us offline if there was at least one offline incidents
		-- or we were offline before the current monitor interval
		is_online = off_count == 0
	end

	if is_online then
		return 'online'
	else
		return 'offline'
	end
end

local function has_default_gw4()
	local default_gw4 = io.open('/var/gluon/state/has_default_gw4', 'r')
	if default_gw4 then
		default_gw4:close()
		return true
	end
	return false
end

local status
if has_default_gw4() then
	gwoffstate_file = io.open(tmp_gwoffstate, 'w')
	gwoffstate_file:write("0")
	gwoffstate_file:close()

	if uci_is(true, 'ssid-changer', 'settings', 'tq_limit_enabled') then
		status = calculate_tq_limit()
	else
		status = 'online'
	end
else
	if gwoffcount >= gwoffmaxcount then
		status = 'offline'
		-- Die erste Minute dieses Ausfalls, die als offline gilt: einmal
		-- zaehlen und gwoffcount ueber die Schwelle heben, damit die folgenden
		-- Minuten desselben Ausfalls nicht erneut zaehlen. Mit Gateway faellt er
		-- oben wieder auf 0. Funktioniert auch bei gwofflinemaxcount = 0.
		if gwoffcount == gwoffmaxcount then
			count_event(tmp_gwlosses)
			gwoffcount = gwoffcount + 1
			gwoffstate_file = io.open(tmp_gwoffstate, 'w')
			gwoffstate_file:write(tostring(gwoffcount))
			gwoffstate_file:close()
		end
	else
		gwoffcount = gwoffcount + 1
		gwoffstate_file = io.open(tmp_gwoffstate, 'w')
		gwoffstate_file:write(tostring(gwoffcount))
		gwoffstate_file:close()
		status = 'online'
	end
end

-- Traegt gerade ein Client-Radio die Offline-SSID? Die Buchfuehrung in /tmp
-- kann verloren gehen (Dateien werden beim Oeffnen gekuerzt und erst beim
-- Schliessen geschrieben, ein Kill dazwischen laesst sie leer, und
-- tonumber('') wird stumm zu 0), waehrend die Offline-SSID im nicht
-- committeten Wireless-Delta weiterlebt. Den Rueckweg allein nach off_count
-- zu entscheiden, feuerte dann nie wieder, und der Knoten bliebe bis zum
-- naechsten Reboot auf der Offline-SSID, mit scheinbar unberuehrter Config.
--
-- Welche Sektionen es gibt, weiss uci - frueher stand hier "for i = 0, 2", was
-- ein viertes Radio stumm uebergangen haette. Gluon 2025.1 unterstuetzt
-- ausdruecklich mehr als zwei Radios (Release Notes zu #3563), und auf Geraeten
-- mit mehreren Radios je Band kann die Nummerierung ohnehin Luecken haben.
local function radio_sections(prefix)
	local out = {}
	uci:foreach('wireless', 'wifi-iface', function(s)
		local name = s['.name']
		if name and name:match('^' .. prefix .. '_radio%d+$') then
			table.insert(out, name)
		end
	end)
	table.sort(out)
	return out
end

local function offline_ssid_is_configured()
	for _, section in ipairs(radio_sections('client')) do
		if uci:get('wireless', section, 'ssid') == offline_ssid then
			return true
		end
	end
	return false
end

-- Die Offline-SSID lebt nur im uci-Delta (uci:save, kein commit), zurueck geht
-- es mit uci:revert. Committet aber jemand anderes waehrend der Offline-Phase
-- - ein "uci commit" von Hand reicht -, steht sie in /etc/config/wireless.
-- Dann fuehrt der revert wieder zu ihr: der Knoten blieb auf der Offline-SSID,
-- und dieser Zweig lief jede Minute erneut samt "wifi reconf" (am 11.09.2026
-- auf dias-mi4a-test2 beobachtet). Ein gluon-reconfigure heilt das, weil
-- 320-gluon-client-bridge-wireless client_radio* mit der Site-SSID neu anlegt.
--
-- Bis dahin setzt das hier die Site-SSID als Delta, genauso wie 320 es tut
-- (config.ap.ssid() je Band), und OWE wieder auf den Zustand des Client-APs.
-- Kein commit: Flash wird nur bei Eingriffen und Updates geschrieben.
local tmp_poisoned = '/tmp/ssid-changer-offline-ssid-committed'

local function repair_committed_offline_ssid()
	local ok, wireless = pcall(require, 'gluon.wireless')
	if not ok then return false end
	local repaired = false
	wireless.foreach_radio(uci, function(radio, index, config)
		local name = 'client_' .. radio['.name']
		if uci:get('wireless', name, 'ssid') ~= offline_ssid then return end
		local ssid = config.ap.ssid()
		if not ssid then return end
		uci:set('wireless', name, 'ssid', ssid)
		local owe = 'owe_' .. radio['.name']
		if uci:get('wireless', owe) then
			uci:set('wireless', owe, 'disabled', uci_is(true, 'wireless', name, 'disabled'))
		end
		repaired = true
	end)
	if repaired then uci:save('wireless') end
	return repaired
end

-- Nur zuruecknehmen, was dieses Skript ins Wireless-Delta geschrieben hat:
-- die SSID der Client-APs und "disabled" der OWE-BSS. Ein vollstaendiges
-- uci:revert('wireless') warf auch das Delta von neanderfunk-ap-timer weg,
-- ein Knoten, der waehrend der Aus-Zeit des Timers wieder online kam,
-- schaltete also sein Client-WLAN wieder an.
-- Die OWE-BSS folgt ihrem Client-AP: Hat ap-timer den aus, bleibt sie auch
-- aus (dieselbe Regel wie repair_committed_offline_ssid()).
local function revert_offline_delta()
	for _, section in ipairs(radio_sections('client')) do
		uci:revert('wireless', section, 'ssid')
	end
	for _, section in ipairs(radio_sections('owe')) do
		uci:revert('wireless', section, 'disabled')
		if uci_is(true, 'wireless', (section:gsub('^owe_', 'client_')), 'disabled') then
			uci:set('wireless', section, 'disabled', '1')
		end
	end
	uci:save('wireless')
end

if status == 'online' then
	log_debug("node is online")
	-- only revert and reconf if we were offline in the current monitoring timeframe or before
	-- to reduce impact
	-- Einmal festgestellt, dass die Offline-SSID gespeichert ist und sich nicht
	-- per Delta ersetzen liess (keine Site-SSID): dann nicht jede Minute
	-- erneut reverten und WLAN neu aufsetzen.
	local stuck = io.open(tmp_poisoned) ~= nil and offline_ssid_is_configured()
	if off_count > 0 or (offline_ssid_is_configured() and not stuck) then
		log("reverting offline ssid back to default wireless config")
		revert_offline_delta()
		if offline_ssid_is_configured() then
			local f = io.open(tmp_poisoned, 'w')
			if f then f:close() end
			if repair_committed_offline_ssid() then
				log("offline ssid is stored in /etc/config/wireless (uci commit while offline?) - site ssid set for runtime, gluon-reconfigure fixes it for good")
			else
				log("offline ssid is stored in /etc/config/wireless and no site ssid to put back - leaving it, gluon-reconfigure fixes it")
			end
		end
		if not wifi_reconf() then
			-- Hier NICHT aufraeumen. Der revert hat den uci-Delta bereits
			-- verworfen, offline_ssid_is_configured() sieht die Offline-SSID
			-- also nicht mehr - wuerde jetzt auch off_count auf 0 fallen,
			-- gaebe es keinen Ausloeser mehr und der Knoten bliebe auf der
			-- Offline-SSID haengen. Genau der Fehler, den dieses Paket schon
			-- einmal hatte. off_count bleibt stehen, der naechste Lauf in
			-- einer Minute versucht es erneut.
			log("wifi reconf skipped, another check is restarting wifi - retrying next run")
			os.exit(0)
		end

		-- Die Offline-Buchfuehrung sofort zuruecksetzen. Ohne das behaelt
		-- off_count seinen alten Wert bis zur naechsten switch_timeframe-Grenze,
		-- dieser Zweig liefe also in jeder folgenden Minute wieder: eine schon
		-- zurueckgenommene Config erneut zuruecknehmen und das WLAN neu starten
		-- (Clients rauswerfen), einmal pro Minute bis zu switch_timeframe
		-- Minuten lang.
		off_count = 0
		file = io.open(tmp, 'w')
		file:write("0")
		file:close()
		state_file = io.open(tmp_state, 'w')
		state_file:write("0")
		state_file:close()
	end
elseif status == 'offline' then
	log_debug("node is considered offline")
	local first = tonumber(uci:get('ssid-changer', 'settings', 'first') or 5)
	-- set SSID offline, only if uptime is less than FIRST or exactly a multiplicative of switch_timeframe
	if uptime_minutes < first or is_switch_time == 0 then

		-- Pruefen, ob off_count mehr als die Haelfte der Monitor-Dauer ist.
		-- Die Haelfte "ist es schon angewandt?" dieses Guards wird aus der
		-- tatsaechlichen Wireless-Config beantwortet statt aus der
		-- is_offline-Buchfuehrung: is_offline wird an jeder Fenstergrenze aus
		-- `status` geschrieben, auch an Grenzen, an denen die SSID NICHT
		-- umgeschaltet wurde (off_count unter der Schwelle). Danach liest es
		-- sich fuer immer als "schon offline", und das blockierte den Wechsel
		-- die ganze Zeit, die ein Knoten offline blieb.
		if not offline_ssid_is_configured() and off_count >= math.floor(monitor_duration / 2) then
			-- if has been offline for at least half checks in monitor duration
			-- set the SSID to the offline SSID
			-- and disable owe client radios
			for _, section in ipairs(radio_sections('client')) do
				if uci:get('wireless', section, 'ssid') then
					uci:set('wireless', section, 'ssid', offline_ssid)
				end
			end
			-- OWE laesst sich nicht umbenennen: der Sinn der Offline-SSID ist,
			-- dass ein Mensch sie sieht, und ein OWE-BSS taucht daneben als
			-- zweites, gleichnamiges Netz auf. Also abschalten statt umbenennen.
			for _, section in ipairs(radio_sections('owe')) do
				if uci:get('wireless', section, 'ssid') then
					uci:set('wireless', section, 'disabled', 1)
				end
			end
			-- save does not commit; der Rueckweg revert_offline_delta() nimmt SSID
			-- und OWE-disabled zurueck (OWE bleibt aus, wenn ap-timer den
			-- Client-AP ausgeschaltet hat).
			uci:save('wireless')
			-- Gezaehlt wird die Entscheidung. Scheitert wifi_reconf, traegt der
			-- uci-Delta die Offline-SSID trotzdem, und dieser Zweig laeuft fuer
			-- denselben Ausfall nicht noch einmal - also genau einmal je Ausfall.
			count_event(tmp_switches)
			log("reconfiguring wifi to offline ssid")
			if not wifi_reconf() then
				-- Der uci-Delta traegt die Offline-SSID schon, angewendet ist
				-- sie nicht. Das ist unkritisch: kommt der Knoten zurueck,
				-- sieht offline_ssid_is_configured() den Delta und raeumt auf;
				-- bleibt er offline, versucht es der naechste Schaltzeitpunkt.
				log("wifi reconf skipped, another check is restarting wifi")
			end
		end
	end
	off_count = off_count + 1
	file = io.open(tmp, 'w')
	file:write(tostring(off_count))
	file:close()
end

if is_switch_time == 0 then
	file = io.open(tmp, 'w')
	state_file = io.open(tmp_state, 'w')

	if status == 'offline' then
		file:write("1")
		state_file:write("1")
	else
		file:write("0")
		state_file:write("0")
	end
	file:close()
	state_file:close()
end
