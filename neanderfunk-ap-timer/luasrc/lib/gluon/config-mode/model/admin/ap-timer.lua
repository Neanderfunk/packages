local uci = require('simple-uci').cursor()

local pkg_i18n = i18n 'neanderfunk-ap-timer'

-- Das mitgelieferte /etc/config/ap-timer hat keine Sections. Sie werden nur
-- in diesem Cursor angelegt, damit die Optionen unten geschrieben werden
-- koennen; f:write() committet sie zusammen mit den Werten. Kein uci:save()
-- hier: Schon das Anzeigen der Seite darf keine Aenderungen hinterlassen (im
-- One-Page-Setup von neanderfunk-setup-mode wird bei jedem Aufruf jedes
-- Formular geladen).
if not uci:get('ap-timer', 'settings') then
	uci:section('ap-timer', 'ap-timer', 'settings')
end

if not uci:get('ap-timer', 'all') then
	uci:section('ap-timer', 'day', 'all')
end

local f = Form(pkg_i18n.translate('AP timer'), pkg_i18n.translate(
	'Switches the client WLAN on and off on a schedule.'))

local sec1 = f:section(Section)

local enabled = sec1:option(Flag, 'enabled', pkg_i18n.translate('Enabled'))
local on = uci:get('ap-timer', 'settings', 'enabled')
enabled.default = on == '1' or on == 'true' or on == 'yes' or on == 'on' or on == 'enabled'
enabled.optional = false
function enabled:write(data)
	uci:set('ap-timer', 'settings', 'enabled', data)
end

local timer_type = sec1:option(ListValue, 'type', pkg_i18n.translate('Type'))
-- "day" ist der einzige Typ; ohne ihn als Default zeigte das Select nach dem
-- Einschalten einen leeren, ungueltigen Eintrag, und die Listen ON/OFF
-- blieben verborgen, bis man die eine Auswahl von Hand traf (Config-Mode-
-- Test, 30.09.2026).
timer_type.default = uci:get('ap-timer', 'settings', 'type') or 'day'
timer_type:depends(enabled, true)
timer_type:value('day', pkg_i18n.translate('Daily'))
function timer_type:write(data)
	uci:set('ap-timer', 'settings', 'type', data)
end

local sec2 = f:section(Section)

local on = sec2:option(DynamicList, 'on', pkg_i18n.translate('On'))
on.default = uci:get_list('ap-timer', 'all', 'on')
on.placeholder = '06:30'
on:depends(timer_type, 'day')
on.optional = false
on.datatype = 'minlength(5)'
function on:write(data)
	uci:set_list('ap-timer', 'all', 'on', data)
end

local off = sec2:option(DynamicList, 'off', pkg_i18n.translate('Off'))
off.default = uci:get_list('ap-timer', 'all', 'off')
off.placeholder = '23:00'
off:depends(timer_type, 'day')
off.optional = false
off.datatype = 'minlength(5)'
function off:write(data)
	uci:set_list('ap-timer', 'all', 'off', data)
end

function f:write()
	uci:commit('ap-timer')
end

return f
