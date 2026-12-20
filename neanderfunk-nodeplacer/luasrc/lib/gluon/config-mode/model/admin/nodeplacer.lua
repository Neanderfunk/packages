-- SPDX-License-Identifier: BSD-2-Clause
-- SPDX-FileCopyrightText: 2026 Neanderfunk / Eulenfunk
--
-- Ein Flag: nodeplacer.settings.disable. Die uci-Option ist ein negativer
-- Schalter (D-009, passend zu den *-disable-Optionen anderer Pakete), aber
-- eine Checkbox "Deaktivieren" fiele auf dieser Seite neben "Automatische
-- Updates" und "Remotezugriff" aus der Reihe. Wie jeder andere Tab hier zeigt
-- sie ein positives Flag "Aktiviert" und dreht es beim Schreiben um.

local uci = require('simple-uci').cursor()

local pkg_i18n = i18n 'neanderfunk-nodeplacer'

-- 510-nodeplacer legt diese Sektion immer an, aber nicht davon ausgehen,
-- dass nodeplacer selbst schon gelaufen ist (etwa direkt nach opkg install).
if not uci:get('nodeplacer', 'settings') then
	uci:section('nodeplacer', 'nodeplacer', 'settings')
	uci:save('nodeplacer')
end

local f = Form(pkg_i18n.translate('Nodeplacer'), pkg_i18n.translate(
	'Nodeplacer can move this node to another domain via a signed '
	.. 'instruction. Untick to prevent this.'))

local s = f:section(Section)

local enabled = s:option(Flag, 'enabled', pkg_i18n.translate('Enabled'))
local disable = uci:get('nodeplacer', 'settings', 'disable')
enabled.default = not (disable == '1' or disable == 'true' or disable == 'yes' or disable == 'on' or disable == 'enabled')
enabled.optional = false
function enabled:write(data)
	uci:set('nodeplacer', 'settings', 'disable', not data)
end

function f:write()
	uci:commit('nodeplacer')
end

return f
