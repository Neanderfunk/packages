local uci = require('simple-uci').cursor()

local pkg_i18n = i18n 'neanderfunk-ssid-changer'

local f = Form(pkg_i18n.translate('Offline SSID'))

local s = f:section(Section, nil, pkg_i18n.translate(
	'Without a connection to the Freifunk network, the node sends an Offline '
	.. 'SSID instead of the normal one, so devices don\'t connect while there '
	.. 'is no internet. If the Offline SSID contains the node name, a faulty '
	.. 'device is easier to find.'
))

local enabled = s:option(Flag, 'enabled', pkg_i18n.translate('Enabled'))
-- wie der Worker es sieht: an, ausser abgeschaltet (jede OpenWrt-Schreibweise)
local on = uci:get('ssid-changer', 'settings', 'enabled')
enabled.default = not (on == '0' or on == 'false' or on == 'no' or on == 'off' or on == 'disabled')

-- local prefix = s:option(Value, 'prefix', pkg_i18n.translate('First part of the Offline SSID'))
-- prefix:depends(enabled, true)
-- prefix.datatype = 'maxlength(32)'
-- prefix.default = uci:get('ssid-changer', 'settings', 'prefix')

function f:write()
	if enabled.data then
		uci:section('ssid-changer', 'settings', 'settings', {
			enabled = '1',
			-- switch_timeframe = switch_timeframe.data or '1440'
			-- tq_limit_max = tq_limit_max.data or '55'
			-- first = first.data or '5'
			-- prefix = prefix.data or 'FF_Offline_'
			-- prefix_owe = prefix.data or 'FF_Off_OWE'
			-- suffix = suffix.data or 'nodename'
			-- tq_limit_min = tq_limit_min.data or '45'
			-- tq_limit_enabled = tq_limit_enabled.data or '0'
		})
	else
		uci:set('ssid-changer', 'settings', 'enabled', '0')
	end

	uci:commit('ssid-changer')
end

return f
