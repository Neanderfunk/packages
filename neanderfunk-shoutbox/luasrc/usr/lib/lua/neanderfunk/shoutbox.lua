-- Einstellungen der Shoutbox und des MeshCore-Moduls. Was am Knoten in /etc/config/shoutbox
-- steht, gewinnt, sonst gilt der Abschnitt "shoutbox" der site.conf bzw. der Domain, sonst die
-- Vorgabe hier. Nichts davon wird nach uci kopiert: Eine geaenderte site.conf wirkt mit dem
-- naechsten Update.
local M = {}

local site = require 'gluon.site'

local MAIN = {
	enabled = true, send = true, domain = true, usb = true, need_module = false,
	gap = 60, keep = 50, port = 8869, device = '',
}

-- Abschnitt companion: So richtet der Dienst ein angestecktes Modul ein
local COMPANION = {
	provision = true,
	name = '',                  -- leer: name_prefix und die letzten vier Stellen der Knoten-ID
	name_prefix = 'DE-FF-',
	owner = 'Freifunk Meshcore Companion',
	freq = 869.618, bw = 62.5, sf = 8, cr = 8,
	tx = 16,
	dutycycle = 10,
	path_hash_mode = 2,
	cad = false,
	rxdelay = 0,
	region = '',                -- leer: Region im Modul bleibt, wie sie ist
}

local function convert(v, default)
	if type(default) == 'boolean' then
		if type(v) == 'boolean' then return v end
		v = tostring(v):lower()
		return v == '1' or v == 'on' or v == 'true' or v == 'yes' or v == 'enabled'
	elseif type(default) == 'number' then
		return tonumber((tostring(v):gsub(',', '.'))) or default
	end
	return tostring(v)
end

local function read(defaults, conf, lookup)
	local ret = {}
	for key, default in pairs(defaults) do
		local v = lookup and lookup(key)
		if v == nil then v = conf[key]() end
		if v == nil then v = default end
		ret[key] = convert(v, default)
	end
	return ret
end

local function default_name(companion)
	local mac = require('gluon.sysconfig').primary_mac or ''
	return companion.name_prefix .. mac:gsub(':', ''):sub(-4):lower()
end

-- mit uci (Cursor) die geltenden Werte, ohne die Vorgaben aus site.conf und Paket
function M.get(uci)
	local function from(section)
		return uci and function(key) return uci:get('shoutbox', section, key) end
	end

	local ret = read(MAIN, site.shoutbox, from('main'))

	local channels = uci and uci:get('shoutbox', 'main', 'channel')
	if channels == nil then channels = site.shoutbox.channels({}) end
	if type(channels) == 'table' then channels = table.concat(channels, ' ') end
	ret.channel = channels

	ret.companion = read(COMPANION, site.shoutbox.companion, from('companion'))
	if ret.companion.name == '' then ret.companion.name = default_name(ret.companion) end

	return ret
end

-- Zuweisungen fuer das Startskript, das Modul als JSON in $companion
function M.shell()
	for key, v in pairs(M.get(require('simple-uci').cursor())) do
		if type(v) == 'boolean' then v = v and 1 or 0 end
		if type(v) == 'table' then v = require('jsonc').stringify(v) end
		print(key .. "='" .. tostring(v):gsub("'", "'\\''") .. "'")
	end
end

return M
