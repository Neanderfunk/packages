-- SPDX-License-Identifier: BSD-3-Clause
--
-- Shoutbox ein und aus, dazu die Einstellungen, die ein angestecktes MeshCore-Modul
-- bekommt. Gespeichert wird nur, was von site.conf und Vorgabe abweicht. Der Rest folgt
-- weiter der site.conf.

local uci = require('simple-uci').cursor()
local shoutbox = require 'neanderfunk.shoutbox'

local pkg_i18n = i18n 'neanderfunk-shoutbox'
local translate = pkg_i18n.translate

local now, inherited = shoutbox.get(uci), shoutbox.get()

-- Nur in diesem Cursor, das Anzeigen der Seite aendert nichts
if not uci:get('shoutbox', 'main') then
	uci:section('shoutbox', 'shoutbox', 'main')
end
if not uci:get('shoutbox', 'companion') then
	uci:section('shoutbox', 'companion', 'companion')
end

local function store(section, key, data, default)
	if data == nil or data == '' or tostring(data) == tostring(default) then
		uci:delete('shoutbox', section, key)
	else
		uci:set('shoutbox', section, key, data)
	end
end

local f = Form(translate('Shoutbox'), translate(
	'Chat page on this node for everyone in the Freifunk network, also without internet access.'))

local s = f:section(Section)

local enabled = s:option(Flag, 'enabled', translate('Enable the shoutbox'))
enabled.default = now.enabled
function enabled:write(data)
	store('main', 'enabled', data, inherited.enabled)
end

local usb = s:option(Flag, 'usb', translate('Use a MeshCore module on the USB port'), translate(
	'Turn this off if something else is connected to the USB port.'))
usb.default = now.usb
usb:depends(enabled, true)
function usb:write(data)
	store('main', 'usb', data, inherited.usb)
end

local m = f:section(Section, translate('MeshCore module'), translate(
	'A MeshCore module (USB companion) takes over these settings when it is plugged in. '
	.. 'It does not have to be set up beforehand.'))
m:depends(usb, true)

local function option(class, key, title, description)
	local o = m:option(class, key, title, description)
	o.default = tostring(now.companion[key])
	o:depends(usb, true)
	function o:write(data)
		store('companion', key, data, inherited.companion[key])
	end
	return o
end

local name = option(Value, 'name', translate('Name'), translate(
	'Visible to everyone in the MeshCore network. At most 31 characters, umlauts count twice, '
	.. 'without [ ] \\ : , ? *'))
name.optional = true
name.placeholder = inherited.companion.name
name.datatype = 'maxlength(31)'
local validate = name.validate
function name:validate()
	return validate(self) and not (self.data and self.data:find('[%[%]\\:,?*%c]'))
end

local owner = option(Value, 'owner', translate('Owner info'), translate(
	'Only passed on if the firmware of the module supports it. Companion firmware 1.19 does not.'))
owner.optional = true
owner.placeholder = inherited.companion.owner
owner.datatype = 'maxlength(119)'

-- Ein von Hand gesetzter Wert ausserhalb der Auswahl bleibt waehlbar
local function list(key, title, description, first, last, label)
	local o = option(ListValue, key, title, description)
	local value = now.companion[key]
	if value < first or value > last or value % 1 ~= 0 then
		o:value(tostring(value), label(value))
	end
	for i = first, last do
		o:value(tostring(i), label(i))
	end
end

list('tx', translate('TX power'), translate(
	'Setting of the radio chip. Known modules with their own amplifier, such as the Heltec V4, '
	.. 'are limited automatically. 500 mW (27 dBm) ERP are permitted.'), 10, 22,
	function(v) return v .. ' dBm' end)

m = f:section(Section, translate('Radio parameters'), translate(
	'Better leave these unchanged. Spreading factor and coding rate must be the same in the whole '
	.. 'MeshCore network. With other values the module hears nobody.'))
m:depends(usb, true)

list('sf', translate('Spreading factor'), nil, 5, 12, tostring)
list('cr', translate('Coding rate'), nil, 5, 8, tostring)

function f:write()
	uci:commit('shoutbox')
end

return f
