-- Einstellungen der Shoutbox. Was am Knoten in /etc/config/shoutbox steht, gewinnt,
-- sonst gilt der Abschnitt "shoutbox" der site.conf bzw. der Domain, sonst die Vorgabe hier.
-- Nichts davon wird nach uci kopiert: Eine geaenderte site.conf wirkt mit dem naechsten Update.
local M = {}

local site = require 'gluon.site'

local function bool(v)
	if type(v) == 'boolean' then return v end
	v = tostring(v):lower()
	return v == '1' or v == 'on' or v == 'true' or v == 'yes' or v == 'enabled'
end

function M.get()
	local uci = require('simple-uci').cursor()

	local function value(key, default)
		local v = uci:get('shoutbox', 'main', key)
		if v == nil then v = site.shoutbox[key]() end
		if v == nil then v = default end
		return v
	end

	local channels = uci:get('shoutbox', 'main', 'channel')
	if channels == nil then channels = site.shoutbox.channels({}) end
	if type(channels) == 'table' then channels = table.concat(channels, ' ') end

	return {
		enabled = bool(value('enabled', true)),
		channel = channels,
		send = bool(value('send', true)),
		domain = bool(value('domain', true)),
		usb = bool(value('usb', true)),
		need_module = bool(value('need_module', false)),
		gap = tonumber(value('gap', 60)) or 60,
		keep = tonumber(value('keep', 50)) or 50,
		port = tonumber(value('port', 8080)) or 8080,
		device = uci:get('shoutbox', 'main', 'device') or '',
	}
end

-- Zuweisungen fuer das Startskript
function M.shell()
	for key, v in pairs(M.get()) do
		if type(v) == 'boolean' then v = v and 1 or 0 end
		print(key .. "='" .. tostring(v):gsub("'", "'\\''") .. "'")
	end
end

return M
