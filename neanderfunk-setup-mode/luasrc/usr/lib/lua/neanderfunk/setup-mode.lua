-- SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
-- SPDX-License-Identifier: BSD-3-Clause
--
-- Der ganze Config-Mode auf einer Seite: der Wizard und jedes Formular der
-- "Erweiterten Einstellungen", gemeinsam gespeichert mit einem
-- "Speichern & Neustarten".
--
-- Die Formulare bleiben, was sie sind. Sie werden geladen, geparst und
-- geschrieben, wie gluon-web-model es tut; dieses Modul entscheidet nur,
-- welche Formulare auf die Seite kommen, wie sie gerendert werden und in
-- welcher Reihenfolge und nach welchen Regeln sie geschrieben werden:
--
--   * alles oder nichts: Es wird nichts geschrieben, solange nicht jedes
--     Formular gueltig ist,
--   * nur Formulare, die tatsaechlich geaendert wurden, werden geschrieben
--     (der Wizard immer: Er schliesst das Setup ab),
--   * die erweiterten Formulare zuerst, der Wizard zuletzt: Sein write
--     setzt "configured", fuehrt gluon-reconfigure aus und rebootet,
--   * waehrend die erweiterten Formulare geschrieben werden, werden
--     uci-Commits zu Saves, und Aufrufe von gluon-reconfigure /
--     Upgrade-Skripten werden uebersprungen: Das gluon-reconfigure des
--     Wizards fuehrt sie alle aus und committet alles einmal (001-reset-uci
--     beginnt mit "uci commit"),
--   * vor jedem write vergessen die Cursor der Formulare, was sie geladen
--     haben (refresh): Aendert ein Formular eine Liste, die ein anderes eben
--     geschrieben hat (die Rollen der WLAN-Baender: WLAN und Privates WLAN),
--     nimmt es sonst dessen Aenderung zurueck.

local glob = require 'posix.glob'
local classes = require 'gluon.web.model.classes'
local webutil = require 'gluon.web.util'
local util = require 'gluon.util'

local instanceof = webutil.instanceof

local M = {}

local BASE = '/lib/gluon/config-mode'
local PKG = 'neanderfunk-setup-mode'
M.PKG = PKG

-- Wizard-Module (lib/gluon/config-mode/wizard/NNNN-<name>.lua) und die
-- Gruppe der Seite, in die sie kommen. Nicht aufgefuehrte Module bekommen
-- eine eigene Gruppe.
local WIZARD_GROUP = {
	['hostname'] = 'node',
	['domain-select'] = 'node',
	['contact-info'] = 'node',
	['geo-location'] = 'geo',
	['mesh-vpn'] = 'vpn',
	['outdoor'] = 'outdoor',
	['autoupdater-info'] = 'updates',
}

local WIZARD_GROUPS = {
	{key = 'node', title = 'Node'},
	{key = 'geo', title = 'Location'},
	{key = 'vpn', title = 'Internet connection'},
	{key = 'outdoor', title = 'Outdoor installation'},
}

-- Gluons Standard-Templates und ihre Gegenstuecke auf der einen Seite.
-- Knoten mit irgendeinem anderen Template (eigene Sections, Warnungen, die
-- Karte) bleiben unberuehrt.
local TEMPLATES = {
	['model/form'] = PKG .. '/form',
	['model/section'] = PKG .. '/section',
	['model/valuewrapper'] = PKG .. '/value',
}


local function walk(node, fn)
	fn(node)
	for _, child in ipairs(node.children or {}) do
		walk(child, fn)
	end
end


-- Wertet die Controller noch einmal aus, wie es der Dispatcher tut, aber in
-- einer Umgebung, die aufzeichnet, statt den Baum zu bauen: Welche Eintraege
-- Formulare sind (model()), mit welchem Paket, Titel und welcher
-- Reihenfolge. Der Baum des Dispatchers behaelt nur Closures, aus denen sich
-- der Name des Models nicht zuruecklesen laesst. Unser eigener Controller
-- wird uebersprungen, damit der urspruengliche Wizard-Eintrag gefunden wird.
function M.scan()
	local entries = {}

	local files = {}
	for _, pattern in ipairs({'*.lua', '*/*.lua'}) do
		for _, path in ipairs(glob.glob(BASE .. '/controller/' .. pattern, 0) or {}) do
			if not path:find('/' .. PKG .. '/', 1, true) then
				table.insert(files, path)
			end
		end
	end

	for _, path in ipairs(files) do
		local pkg
		local function marker(kind, arg)
			return {kind = kind, arg = arg}
		end
		local env = setmetatable({
			package = function(name) pkg = name end,
			node = function() return {nodes = {}} end,
			entry = function(p, target, title, order)
				local e = {path = p, target = target or {}, title = title, order = order, pkg = pkg}
				entries[table.concat(p, '/')] = e
				return e
			end,
			alias = function(...) return marker('alias', {...}) end,
			call = function() return marker('call') end,
			template = function(view) return marker('template', view) end,
			model = function(name) return marker('model', name) end,
			_ = function(text) return text end,
		}, {__index = _G})

		local ctl = loadfile(path)
		if ctl then
			setfenv(ctl, env)
			pcall(ctl)
		end
	end

	local scan = {forms = {}, pages = {}}
	for _, e in pairs(entries) do
		local p = e.path
		if #p == 1 and p[1] == 'wizard' and e.target.kind == 'model' then
			scan.wizard = {model = e.target.arg, pkg = e.pkg}
		elseif #p == 2 and p[1] == 'admin' and e.title then
			local item = {name = p[2], title = e.title, order = e.order or 100, pkg = e.pkg}
			if e.target.kind == 'model' then
				item.model = e.target.arg
				table.insert(scan.forms, item)
			else
				table.insert(scan.pages, item)
			end
		end
	end

	local function byorder(a, b)
		if a.order ~= b.order then
			return a.order < b.order
		end
		return a.name < b.name
	end
	table.sort(scan.forms, byorder)
	table.sort(scan.pages, byorder)

	return scan
end


-- Laedt eine Model-Datei. Entspricht load() in gluon/web/model.lua, das nicht
-- exportiert wird: Die Datei laeuft in einer Umgebung aus den Model-Klassen
-- und dem i18n ihres Pakets und liefert ein oder mehrere Formulare.
local function load_model(renderer, name, pkg)
	local func = assert(loadfile(BASE .. '/model/' .. name .. '.lua'))

	local i18n = setmetatable({
		i18n = renderer.i18n,
	}, {
		__index = renderer.i18n(pkg),
	})

	setfenv(func, setmetatable({}, {
		__index = function(_, key)
			return classes[key] or i18n[key] or _G[key]
		end,
	}))

	local maps = {func()}
	for k, map in ipairs(maps) do
		assert(instanceof(map, classes.Node), 'model definition returned an invalid model object')
		map.index = k
	end
	return maps
end

-- Laedt den Wizard und vermerkt, welches Modul welche Section hinzugefuegt
-- hat. wizard.lua fuehrt jedes Modul als
-- "setfenv(assert(loadfile(file)), getfenv())()(f, uci)" aus; fuer diesen
-- einen Aufruf wird loadfile umhuellt, damit die Modul-Funktion die Sections
-- meldet, die sie angehaengt hat. Laedt wizard.lua seine Module je anders,
-- bleiben die Herkuenfte leer, und die Seite faellt auf eine Gruppe ohne
-- Titel zurueck.
local function load_wizard(renderer, wizard)
	local origin = {}
	local real = loadfile

	_G.loadfile = function(path, ...)
		local chunk, err = real(path, ...)
		local name = chunk and type(path) == 'string'
			and path:match('/config%-mode/wizard/%d*%-?([^/]+)%.lua$')
		if not name then
			return chunk, err
		end

		return function(...)
			setfenv(chunk, getfenv(1))
			local section = chunk(...)
			return function(form, ...)
				local before = #form.children
				section(form, ...)
				for i = before + 1, #form.children do
					origin[form.children[i]] = name
				end
			end
		end
	end

	local ok, maps = pcall(load_model, renderer, wizard.model, wizard.pkg)
	_G.loadfile = real
	if not ok then
		error(maps, 0)
	end

	return maps[1], origin
end


local function normalize(node, value)
	if instanceof(node, classes.Flag) then
		return value and '1' or '0'
	end
	if type(value) == 'table' then
		local list = {}
		for _, v in ipairs(value) do
			if v ~= '' then
				table.insert(list, tostring(v))
			end
		end
		if instanceof(node, classes.MultiListValue) then
			table.sort(list)
		end
		return table.concat(list, '\n')
	end
	if value == nil then
		return ''
	end
	value = tostring(value)
	if instanceof(node, classes.TextValue) then
		-- Browser schicken Textarea-Zeilen mit CRLF.
		value = util.trim(value:gsub('\r', ''))
	end
	return value
end

-- Was die Seite pro Feld zeigte, abgegriffen, bevor die Anfrage geparst
-- wird.
local function snapshot(map)
	walk(map, function(node)
		if instanceof(node, classes.AbstractValue) then
			node.nf_initial = normalize(node, node:cfgvalue())
		end
	end)
end

local function changed(map)
	local result = false
	walk(map, function(node)
		if instanceof(node, classes.AbstractValue) and node.state == classes.FORM_VALID
				and normalize(node, node.data) ~= node.nf_initial then
			result = true
		end
	end)
	return result
end

local function has_error(map)
	local result = map.errmessage ~= nil
	walk(map, function(node)
		if node.error then
			result = true
		end
	end)
	return result
end

local function find_option(map, name)
	local found
	walk(map, function(node)
		if not found and node.name == name and instanceof(node, classes.AbstractValue) then
			found = node
		end
	end)
	return found
end

local function retemplate(map)
	walk(map, function(node)
		local t = TEMPLATES[node.template]
		if t and node.package == 'gluon-web-model' then
			node.template = t
			node.package = PKG
		end
	end)
end


-- Die Meldung unter einem Feld, dessen Pruefung scheiterte, aus dem, was
-- das Feld erwartet. gluon-web-model selbst kennt nur "invalid".
local function error_text(t, node)
	if instanceof(node, classes.Flag) then
		return nil -- a switch cannot be wrong
	end
	local dt = node.datatype
	local name, a, b = (dt or ''):match('^([%w]+)%(([^,%)]+),?([^%)]*)%)$')
	name = name or dt

	if name == 'minlength' then
		if tonumber(a) and tonumber(a) <= 1 then
			return t('This field is required.')
		end
		return t('At least %s characters.'):format(a)
	elseif name == 'maxlength' then
		return t('At most %s characters.'):format(a)
	elseif name == 'ipaddr' then
		return t('Not a valid IP address.')
	elseif name == 'ip4addr' then
		return t('Not a valid IPv4 address.')
	elseif name == 'ip6addr' then
		return t('Not a valid IPv6 address.')
	elseif name == 'float' or name == 'ufloat' then
		return t('Please enter a number.')
	elseif name == 'integer' or name == 'uinteger' then
		return t('Please enter a whole number.')
	elseif name == 'irange' then
		return t('A whole number from %s to %s.'):format(a, b)
	elseif name == 'range' then
		return t('A number from %s to %s.'):format(a, b)
	elseif name == 'wpakey' then
		return t('The key needs 8 to 63 characters.')
	elseif not dt and not node.optional then
		return t('This field is required.')
	end
	return t('Please check this input.')
end

-- Ob root ein Passwort hat (gluon-web-admin sperrt es mit passwd -l).
local function password_is_set()
	for line in io.lines('/etc/shadow') do
		local hash = line:match('^root:([^:]*):')
		if hash then
			return hash ~= '' and not hash:match('^[!*]')
		end
	end
	return false
end

-- Auf der einen Seite heisst ein leeres Passwortfeld "unveraendert", das
-- Entfernen eines Passworts braucht also einen eigenen Schalter. Er wird
-- dem Passwort-Formular von gluon-web-admin hinzugefuegt und blendet beide
-- Felder aus; das eigene write() des Formulars macht dann, was es mit leeren
-- Feldern immer getan hat: passwd -l root. Nur angeboten, solange ein
-- Passwort gesetzt ist.
local function add_password_removal(t, map)
	local pw1, pw2 = find_option(map, 'pw1'), find_option(map, 'pw2')
	if not (pw1 and pw2 and pw1.parent == pw2.parent) or not password_is_set() then
		return
	end

	local section = pw1.parent
	local remove = section:option(classes.Flag, 'nf_pwremove', t('Remove password'),
		t('Log in with the SSH keys above only. Without keys there is no remote access at all.'))
	remove.default = false

	-- als Erstes in der Section, ueber den Passwortfeldern
	table.insert(section.children, 1, table.remove(section.children))
	for i, child in ipairs(section.children) do
		child.index = i
	end

	pw1:depends(remove, false)
	pw2:depends(remove, false)
end


-- Fuehrt fn aus, mit Commits als Saves und uebersprungenen
-- Reconfigure-Aufrufen, siehe Anfang dieser Datei.
local function deferred(fn)
	local Cursor = getmetatable(require('simple-uci').cursor()).__index
	local execute = os.execute

	Cursor.commit = function(self, config)
		return self:save(config)
	end
	os.execute = function(cmd)
		if type(cmd) == 'string' and (cmd:find('gluon-reconfigure', 1, true)
				or cmd:find('/lib/gluon/upgrade/', 1, true)) then
			return 0
		end
		return execute(cmd)
	end

	local ok, err = pcall(fn)

	Cursor.commit = nil
	os.execute = execute

	if not ok then
		error(err, 0)
	end
end


-- Fuehrt fn aus und sammelt in list jeden Cursor, den simple-uci dabei
-- ausgibt.
local function record_cursors(list, fn, ...)
	local simple = require('simple-uci')
	local real = simple.cursor
	simple.cursor = function(...)
		local c = real(...)
		table.insert(list, c)
		return c
	end
	local ok, ret = pcall(fn, ...)
	simple.cursor = real
	return ok, ret
end

-- Laesst die Cursor alles Geladene vergessen. Der naechste Zugriff liest
-- /etc/config samt der Deltas in /tmp/.uci neu, sieht also, was andere
-- Formulare inzwischen gespeichert haben.
local function refresh(cursors)
	for _, c in ipairs(cursors) do
		for _, config in ipairs(c:list_configs() or {}) do
			c:unload(config)
		end
	end
end


local function build(renderer, scan)
	local t = renderer.i18n(PKG).translate
	local page = {groups = {}, setup = {}, intro = {}, maps = {}, links = scan.links or {}, cursors = {}}

	local wizard, origin = load_wizard(renderer, scan.wizard)
	wizard.name = 'nf-wizard'
	page.wizard = wizard

	for _, form in ipairs(scan.forms) do
		local group = {
			key = form.name,
			title = renderer.i18n(form.pkg).translate(form.title),
			url = 'admin/' .. form.name,
		}
		local ok, maps = record_cursors(page.cursors, load_model, renderer, form.model, form.pkg)
		if ok then
			group.maps = maps
			for k, map in ipairs(maps) do
				map.name = 'nf-' .. form.name .. (#maps > 1 and ('-' .. (map.name or k)) or '')
				map.nf_title = map.title and #map.title > 0 and map.title ~= group.title
				table.insert(page.maps, map)
			end
		else
			group.maps = {}
			group.err = tostring(maps)
		end
		table.insert(page.groups, group)
	end

	-- Die Outdoor-Installation wird upstream zweimal abgefragt: im Wizard
	-- (gluon-config-mode-outdoor, nur Outdoor-Geraete) und in den
	-- WLAN-Einstellungen. Auf einer Seite erscheint sie einmal. Die aus dem
	-- WLAN bleibt, ihre HT-Modus-Optionen und der 5-GHz-Mesh-Schalter haengen
	-- davon ab. Wo der Wizard fragte (Outdoor-Geraete), rueckt sie anstelle
	-- der aus dem Wizard nach oben in den Setup-Teil; sonst bleibt sie in den
	-- WLAN-Einstellungen.
	local wizard_asks_outdoor = false
	for _, name in pairs(origin) do
		if name == 'outdoor' then
			wizard_asks_outdoor = true
		end
	end

	local outdoor_moved
	for _, group in ipairs(page.groups) do
		if group.key == 'wifi-config' and wizard_asks_outdoor then
			for _, map in ipairs(group.maps) do
				for _, section in ipairs(map.children) do
					for _, option in ipairs(section.children) do
						if option.name == 'outdoor' then
							outdoor_moved = section
						end
					end
				end
			end
		end
	end

	local groups = {}
	local function group(key, title)
		if not groups[key] then
			groups[key] = {key = key, title = title and t(title), sections = {}}
		end
		return groups[key]
	end
	for _, g in ipairs(WIZARD_GROUPS) do
		group(g.key, g.title)
	end
	group('updates')

	local order = {'node', 'geo', 'vpn', 'outdoor'}
	local kept = {}
	for i, section in ipairs(wizard.children) do
		local name = origin[section]
		local key = name and (WIZARD_GROUP[name] or name)
		if i == 1 and not name then
			table.insert(page.intro, section)
			table.insert(kept, section)
		elseif key == 'outdoor' and outdoor_moved then
			-- entfernt: nicht geparst, nicht geschrieben, nicht gezeigt
		else
			key = key or 'wizard'
			if not groups[key] then
				group(key)
				table.insert(order, key)
			end
			table.insert(groups[key].sections, section)
			table.insert(kept, section)
		end
	end
	wizard.children = kept

	if outdoor_moved then
		-- Weiter eine Section des WLAN-Formulars (mit ihm geparst und
		-- geschrieben); das Formular-Template ueberspringt sie, der Setup-Teil
		-- rendert sie.
		outdoor_moved.nf_moved = true
		outdoor_moved.title = nil -- die Gruppenueberschrift sagt es schon
		table.insert(groups.outdoor.sections, outdoor_moved)
	end

	table.insert(order, 'updates')
	for _, key in ipairs(order) do
		local g = groups[key]
		if g and #g.sections > 0 then
			g.callout = (key == 'updates')
			table.insert(page.setup, g)
		end
	end

	table.insert(page.maps, wizard)
	for _, map in ipairs(page.maps) do
		if map ~= wizard then
			add_password_removal(t, map)
		end
		retemplate(map)
		snapshot(map)
		walk(map, function(node)
			if instanceof(node, classes.AbstractValue) then
				node.nf_errtext = error_text(t, node)
			end
		end)
	end

	page.text = {
		on = t('On'),
		off = t('Off'),
		client = t('client'),
		mesh = t('mesh'),
		static = t('static'),
		auto = t('auto'),
		noclient = t('no client'),
		nochanges = t('No changes'),
		change1 = t('1 unsaved change'),
		changeN = t('%d unsaved changes'),
		invalid1 = t('One field needs a correction. Nothing was saved.'),
		invalidN = t('%d fields need a correction. Nothing was saved.'),
		saving = t('Saving...'),
		keys0 = t('No SSH keys'),
		keys1 = t('1 SSH key'),
		keysN = t('%d SSH keys'),
		pwset = t('password set'),
		pwnone = t('no password'),
		pwnew = t('new password'),
		pwremove = t('password will be removed'),
		pwmismatch = t('The passwords do not match.'),
	}

	return page
end


local function submit(http, page)
	local state = {}
	local wizard = page.wizard

	for _, map in ipairs(page.maps) do
		map:parse(http)
	end
	if wizard.state == classes.FORM_NODATA then
		return state
	end

	for _, map in ipairs(page.maps) do
		if map.state == classes.FORM_INVALID then
			state.invalid = true
		end

		-- Passwort und Bestaetigung (gluon-web-admin) werden erst im write des
		-- Formulars verglichen, nachdem alles andere geschrieben worden waere.
		local pw1, pw2 = find_option(map, 'pw1'), find_option(map, 'pw2')
		if pw1 and pw2 and pw1.data ~= pw2.data then
			pw2.error = true
			pw2.nf_errtext = page.text.pwmismatch
			state.invalid = true
		end
	end
	if state.invalid then
		return state
	end

	deferred(function()
		for _, group in ipairs(page.groups) do
			for _, map in ipairs(group.maps) do
				if changed(map) then
					refresh(page.cursors)
					map:handle()
				end
			end
		end
	end)

	for _, group in ipairs(page.groups) do
		for _, map in ipairs(group.maps) do
			if map.errmessage then
				state.failed = true
			end
		end
	end
	if state.failed then
		return state
	end

	wizard:handle()
	state.done = (wizard.template == 'wizard/reboot')
	return state
end


function M.run(http, renderer, scan)
	local page = build(renderer, scan)
	local state = {}

	-- Ein "Speichern & Neustarten" laeuft schon oder ist fertig: Mit dem
	-- Firmware-Patch wizard-save-lock wartet wizard.lua dann darauf und
	-- liefert statt des Wizards ein leeres Formular mit dem Reboot-Template.
	-- Die Reboot-Seite zeigen, bei einem GET und vor allem bei einem zweiten
	-- POST (Doppeltipp), der die erweiterten Formulare nicht noch einmal
	-- schreiben darf. Ohne den Patch ist das Template an dieser Stelle nie
	-- das Reboot-Template.
	if page.wizard.template == 'wizard/reboot' then
		renderer.render_layout(PKG .. '/reboot', {wizard = page.wizard}, PKG, {hidenav = true})
		return
	end

	if http:getenv('REQUEST_METHOD') == 'POST' then
		state = submit(http, page)
		if state.done then
			renderer.render_layout(PKG .. '/reboot', {wizard = page.wizard}, PKG, {hidenav = true})
			return
		end
	end

	for _, group in ipairs(page.groups) do
		for _, map in ipairs(group.maps) do
			if has_error(map) then
				group.open = true
			end
		end
	end

	renderer.render_layout(PKG .. '/page', {
		page = page,
		state = state,
		release = util.trim(util.readfile('/lib/gluon/release') or ''),
	}, PKG)
end

-- Lebenszeichen fuer die LAN-Seite des Setup-Mode, wie cgi-bin/alive.
function M.touch()
	local up = (util.readfile('/proc/uptime') or ''):match('^%d+')
	local f = up and io.open('/var/gluon/setup-mode/activity', 'w')
	if f then
		f:write(up, '\n')
		f:close()
	end
end

-- Minuten ohne Eingabe, nach denen der Setup-Mode in einem fremden Netz von
-- selbst speichert und neu startet; nil, wenn das gerade nicht gilt.
function M.lan_exit_minutes()
	local state = util.trim(util.readfile('/var/gluon/setup-mode/lan-state') or '')
	if state ~= 'client' and state ~= 'freifunk' then
		return nil
	end
	local f = io.popen('/lib/gluon/neanderfunk-setup-mode/autoexit conf; /lib/gluon/neanderfunk-setup-mode/lan conf')
	local auto, lan = f:read('*l') or '', f:read('*l') or ''
	f:close()
	local timeout = tonumber(lan:match(' (%d+)$'))
	if auto:match('^1 ') and timeout then
		return math.floor(timeout / 60)
	end
end

return M
