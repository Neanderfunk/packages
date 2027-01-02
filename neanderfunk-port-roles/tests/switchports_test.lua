-- SPDX-License-Identifier: BSD-3-Clause
-- SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
--
-- Host-Test fuer switchports.lua: Belegung je Modell, Rollen setzen, aufheben,
-- Fehlerfaelle. Aufruf aus dem Paketverzeichnis: lua5.1 tests/switchports_test.lua

package.path = 'luasrc/usr/lib/lua/?.lua;' .. package.path

local SYS, NETDEVS, BOARD, NAME = {}, {}, {}, ''
package.loaded['gluon.sysconfig'] = setmetatable({}, { __index = function(_, k) return SYS[k] end })
package.loaded['gluon.util'] = {
	contains = function(t, v) for _, x in ipairs(t or {}) do if x == v then return true end end return false end,
	trim = function(s) return (s:gsub('^%s+', ''):gsub('%s+$', '')) end,
	readfile = function(p) return p == '/tmp/sysinfo/board_name' and NAME .. '\n' or nil end,
}
package.loaded['posix.unistd'] = {
	access = function(p) return NETDEVS[p:match('[^/]+$')] and 0 or nil end,
	readlink = function() return nil end,
}
package.loaded['bit32'] = { band = function(a) return a end, bor = function(a) return a end }
package.loaded['hash'] = { md5 = function() return ('0'):rep(32) end }
package.loaded['jsonc'] = { load = function() return BOARD end }

-- uci im Speicher: nur das, was die Module benutzen
local function new_uci(sections)
	local data, order, u = {}, {}, {}
	for _, s in ipairs(sections) do
		data[s[1]] = s[2]
		data[s[1]]['.type'] = s[3] or 'interface'
		table.insert(order, s[1])
	end
	function u:get(_, sec, opt)
		if not data[sec] then return nil end
		if not opt then return data[sec]['.type'] end
		return data[sec][opt]
	end
	function u:get_list(_, sec, opt)
		local v, c = data[sec] and data[sec][opt], {}
		for i, x in ipairs(type(v) == 'table' and v or { v }) do c[i] = x end
		return c
	end
	function u:set(_, sec, opt, v) data[sec][opt] = v end
	u.set_list = u.set
	function u:delete(_, sec, opt)
		if opt then if data[sec] then data[sec][opt] = nil end return end
		data[sec] = nil
		for i, n in ipairs(order) do if n == sec then table.remove(order, i) break end end
	end
	function u:section(_, typ, name, values)
		if not data[name] then table.insert(order, name) end
		data[name] = { ['.type'] = typ }
		for k, v in pairs(values or {}) do data[name][k] = v end
	end
	function u:foreach(_, typ, fn)
		for _, n in ipairs({ unpack(order) }) do
			if data[n] and data[n]['.type'] == typ then
				local c = { ['.name'] = n }
				for k, v in pairs(data[n]) do c[k] = v end
				fn(c)
			end
		end
	end
	function u.dump()
		local out = {}
		for _, n in ipairs(order) do
			local s = data[n]
			if s['.type'] == 'interface' then
				local r = type(s.role) == 'table' and table.concat(s.role, '+') or s.role or ''
				if r == '' then r = '-' end
				table.insert(out, n:gsub('^iface_', '') .. '=' .. tostring(s.name) .. ':' .. r)
			end
		end
		return table.concat(out, ' ')
	end
	return u
end

local sp = require 'neanderfunk.switchports'
local portroles = require 'neanderfunk.portroles'

local fails = 0
local function check(title, got, want)
	if got ~= want then
		fails = fails + 1
		print('FAIL ' .. title .. '\n  got:  ' .. tostring(got) .. '\n  want: ' .. tostring(want))
	else
		print('ok   ' .. title)
	end
end

-- board.json, wie ucidef_add_switch es schreibt
local function one_cpu(name)
	NAME, NETDEVS, SYS = name, { eth0 = true }, { lan_ifname = 'eth0.1', wan_ifname = 'eth0.2' }
	BOARD = { switch = { switch0 = {
		ports = { { num = 0, device = 'eth0', need_tag = false, want_untag = false },
			{ num = 2, role = 'lan', index = 1 }, { num = 3, role = 'lan', index = 2 },
			{ num = 4, role = 'lan', index = 3 }, { num = 5, role = 'lan', index = 4 }, { num = 1, role = 'wan' } },
		roles = { { role = 'lan', ports = '2 3 4 5 0t', device = 'eth0.1' }, { role = 'wan', ports = '1 0t', device = 'eth0.2' } },
	} } }
end
local function two_cpu(name)
	NAME, NETDEVS, SYS = name, { eth0 = true, eth1 = true }, { lan_ifname = 'eth1', wan_ifname = 'eth0' }
	BOARD = { switch = { switch0 = {
		ports = { { num = 0, device = 'eth1' }, { num = 2, role = 'lan' }, { num = 3, role = 'lan' },
			{ num = 4, role = 'lan' }, { num = 5, role = 'lan' }, { num = 6, device = 'eth0' }, { num = 1, role = 'wan' } },
		roles = { { role = 'lan', ports = '2 3 4 5 0', device = 'eth1' }, { role = 'wan', ports = '1 6', device = 'eth0' } },
	} } }
end
local function wr1043()
	NAME, NETDEVS, SYS = 'tplink,tl-wr1043nd-v2', { eth0 = true, eth1 = true }, { lan_ifname = 'eth1', wan_ifname = 'eth0' }
	BOARD = { switch = { switch0 = {
		ports = { { num = 0, device = 'eth1' }, { num = 1, role = 'lan', index = 4 }, { num = 2, role = 'lan', index = 3 },
			{ num = 3, role = 'lan', index = 2 }, { num = 4, role = 'lan', index = 1 }, { num = 5, role = 'wan' }, { num = 6, device = 'eth0' } },
		roles = { { role = 'lan', ports = '1 2 3 4 0', device = 'eth1' }, { role = 'wan', ports = '5 6', device = 'eth0' } },
	} } }
end
local function fresh(lan, wan)
	return new_uci({
		{ 'iface_wan', { name = '/wan', role = wan or { 'uplink' } } },
		{ 'iface_lan', { name = '/lan', role = lan or { 'client' } } },
	})
end
local function vlans(plan)
	local t = {}
	for _, v in ipairs(plan and plan.vlans or {}) do table.insert(t, v.vlan .. '=' .. v.ports) end
	return table.concat(t, ', ')
end
-- jeder Switch-Port hoechstens in einem VLAN, WAN immer im WAN-VLAN, und das
-- LAN-VLAN 1 nie benutzt
local function sane(plan, layout)
	local seen = {}
	for _, v in ipairs(plan.vlans) do
		if v.vlan == 1 then return 'VLAN 1 benutzt' end
		for p in v.ports:gmatch('%S+') do
			local num = tonumber(p)
			if num and num ~= 0 and num ~= 6 then
				if seen[num] then return 'Port ' .. num .. ' doppelt' end
				seen[num] = v.vlan
			end
		end
	end
	if seen[layout.wan] ~= layout.wan_vid then return 'WAN nicht im WAN-VLAN' end
	return 'ok'
end

-- Abnahme-Belegung auf allen fuenf Modellen
for _, m in ipairs({ 'tplink,archer-c7-v4', 'tplink,archer-c7-v5', 'tplink,archer-a7-v5' }) do
	one_cpu(m)
	local u = fresh()
	sp.set_role(u, 'lan1', { 'uplink' }); sp.set_role(u, 'lan2', { 'mesh' })
	local p, l = sp.set_role(u, 'lan3', { 'mesh' })
	check(m, vlans(p), '2=2 1 0t, 10=5 0t, 12=3 0t, 13=4 0t')
	check(m .. ' gluon', u.dump(), 'wan=/wan:uplink lan=/lan:- lan1=/wan:uplink lan2=eth0.12:mesh lan3=eth0.13:mesh lan4=eth0.10:client')
	check(m .. ' plausibel', sane(p, l), 'ok')
end
for _, m in ipairs({ 'tplink,archer-c7-v2', 'tplink,archer-c5-v1' }) do
	two_cpu(m)
	local u = fresh()
	sp.set_role(u, 'lan1', { 'uplink' }); sp.set_role(u, 'lan2', { 'mesh' })
	local p, l = sp.set_role(u, 'lan3', { 'mesh' })
	check(m, vlans(p), '2=2 1 6, 10=5 0t, 12=3 0t, 13=4 0t')
	check(m .. ' gluon', u.dump(), 'wan=/wan:uplink lan=/lan:- lan1=/wan:uplink lan2=eth1.12:mesh lan3=eth1.13:mesh lan4=eth1.10:client')
	check(m .. ' plausibel', sane(p, l), 'ok')
end

-- alle Kombinationen, mit WAN uplink und ohne
local bad, count = 0, 0
for _, setup in ipairs({ function() one_cpu('tplink,archer-c7-v5') end, function() two_cpu('tplink,archer-c7-v2') end }) do
	setup()
	local opts = { { 'uplink' }, { 'mesh' }, { 'client' }, {} }
	for _, wan in ipairs({ { 'uplink' }, { 'mesh' } }) do
		for a = 1, 4 do for b = 1, 4 do for c = 1, 4 do for d = 1, 4 do
			local u = fresh({ 'mesh' }, wan)
			sp.set_role(u, 'lan1', opts[a]); sp.set_role(u, 'lan2', opts[b]); sp.set_role(u, 'lan3', opts[c])
			local p, l = sp.set_role(u, 'lan4', opts[d])
			count = count + 1
			if a == 3 and b == 3 and c == 3 and d == 3 then
				if sp.is_split(u) or u.dump() ~= 'wan=/wan:' .. wan[1] .. ' lan=/lan:client' then bad = bad + 1 end
			elseif not p or sane(p, l) ~= 'ok' then
				bad = bad + 1
			end
		end end end end
	end
end
check('alle Kombinationen (' .. count .. ')', bad, 0)

-- WAN-Buchse defekt: uplink nur an lan1
two_cpu('tplink,archer-c7-v2')
local u = fresh({ 'client' }, {})
local p = sp.set_role(u, 'lan1', { 'uplink' })
check('uplink ohne WAN', vlans(p), '2=1 6, 10=3 4 5 0t, 15=2 0t')
check('uplink ohne WAN gluon', u:get('gluon', 'iface_lan1', 'name'), 'eth1.15')
u:set('gluon', 'iface_wan', 'role', { 'uplink' })
check('WAN wieder uplink', vlans(sp.refresh(u)), '2=2 1 6, 10=3 4 5 0t')
check('WAN wieder uplink, Name', u:get('gluon', 'iface_lan1', 'name'), '/wan')

-- iface_lan bekommt wieder eine Rolle (Gluons Netzwerkseite)
u:set('gluon', 'iface_lan', 'role', { 'mesh' })
check('Gruppenrolle gewinnt', tostring(sp.normalize(u)) .. ' ' .. u.dump(), 'true wan=/wan:uplink lan=/lan:mesh')

-- Gruppe mesh: die uebrigen Ports erben mesh, jeder sein VLAN
u = fresh({ 'mesh' })
check('Gruppe mesh, lan1 client', vlans(sp.set_role(u, 'lan1', { 'client' })), '2=1 6, 10=2 0t, 12=3 0t, 13=4 0t, 14=5 0t')
check('Mesh-Modus separate', portroles.get_mode(u), 'separate')
check('Labels', portroles.switch_labels(u)['eth1.13'], 'lan3')
check('Mesh-Name', portroles.mesh_ifname('lan3', 2), 'mesh_lan3')
check('ohne Aufteilung isolate', portroles.get_mode(fresh()), 'isolate')

-- Standard-Belegung fuer den Setup-Modus und den Fehlerfall, auch fuer ein
-- fremdes Modell
two_cpu('tplink,unbekannt')
local def = sp.default_vlans()
check('Standard-Belegung', def[1].role .. def[1].vlan .. '=' .. def[1].ports .. ' ' .. def[2].role .. def[2].vlan .. '=' .. def[2].ports, 'lan1=2 3 4 5 0 wan2=1 6')
check('Standard-Belegung als uci', sp.default_config():match("vlan '1'%s+option ports '([^']+)'"), '2 3 4 5 0')
two_cpu('tplink,archer-c7-v2')

-- Seite "Ports"
local rows = {}
for _, r in ipairs(portroles.rows(u)) do table.insert(rows, (r.port or '[]') .. '/' .. r.section) end
check('Zeilen', table.concat(rows, ' '), 'eth0/iface_wan lan1/iface_lan1 lan2/iface_lan2 lan3/iface_lan3 lan4/iface_lan4')
check('kein Gruppen-Hinweis', #portroles.group_only_sections(u), 0)
portroles.apply(u, { lan1 = { 'uplink' }, lan4 = { 'client' } })
check('Seite setzt Rollen', u.dump(), 'wan=/wan:uplink lan=/lan:- lan1=/wan:uplink lan2=eth1.12:mesh lan3=eth1.13:mesh lan4=eth1.10:client')
portroles.apply(u, { eth0 = { 'mesh' } })
check('Seite setzt WAN, lan1 bleibt uplink', u.dump(), 'wan=/wan:mesh lan=/lan:- lan1=eth1.15:uplink lan2=eth1.12:mesh lan3=eth1.13:mesh lan4=eth1.10:client')

-- Fehlerfaelle: nichts wird geschrieben, es gibt einen Grund
local function refused(title, setup, sections, port, want)
	setup()
	local v = sections()
	local before = v.dump()
	local plan, reason = sp.set_role(v, port or 'lan1', { 'mesh' })
	check(title, tostring(plan) .. ' ' .. tostring(reason):sub(1, #want), 'nil ' .. want)
	check(title .. ', unveraendert', v.dump(), before)
end
refused('fremdes Modell', function() two_cpu('tplink,archer-c6-v2') end, fresh, nil, 'Modell nicht freigegeben')
refused('1043 ohne Testschalter', wr1043, fresh, nil, 'Modell nicht freigegeben')
refused('board.json passt nicht', function() one_cpu('tplink,archer-c7-v5'); BOARD.switch.switch0.ports[2].index = 4 end, fresh, nil, 'LAN-Ports in board.json')
refused('kein Switch', function() one_cpu('tplink,archer-c7-v5'); BOARD = {} end, fresh, nil, 'kein switch0')
refused('unbekannter Port', function() one_cpu('tplink,archer-c7-v5') end, fresh, 'lan5', 'unbekannter Port')
refused('fremde Sektion', function() one_cpu('tplink,archer-c7-v5') end, function()
	return new_uci({ { 'iface_wan', { name = '/wan', role = { 'uplink' } } }, { 'iface_lan', { name = '/lan' } }, { 'iface_x', { name = 'eth0.7', role = { 'mesh' } } } })
end, nil, 'gluon.iface_x benutzt')
refused('mehrere Rollen an lan', function() one_cpu('tplink,archer-c7-v5') end, function() return fresh({ 'uplink', 'mesh' }) end, nil, 'lan hat mehrere Rollen')

one_cpu('tplink,archer-c7-v5')
u = fresh(); sp.set_role(u, 'lan1', { 'mesh' })
u:set('gluon', 'iface_lan2', 'role', { 'uplink', 'mesh' })
check('zwei Rollen an einem Port', tostring((sp.current_plan(u))), 'nil')
u:set('gluon', 'iface_lan2', 'role', { 'client' }); u:set('gluon', 'iface_lan2', 'switch_port', 'lan1')
check('Port doppelt', tostring((sp.current_plan(u))), 'nil')

-- 1043 mit Testschalter: Beschriftung laeuft rueckwaerts
wr1043()
u = new_uci({ { 'iface_wan', { name = '/wan', role = { 'uplink' } } }, { 'iface_lan', { name = '/lan', role = { 'mesh' } } },
	{ 'port_roles', { switch_test = '1' }, 'port_roles' } })
sp.set_role(u, 'lan1', { 'uplink' })
check('1043', vlans(sp.set_role(u, 'lan2', { 'client' })), '2=4 5 6, 10=3 0t, 13=2 0t, 14=1 0t')

-- Wechsel auf DSA und zurueck, je Modell. Interface und MAC der Mesh-Ports
-- duerfen sich dabei nicht aendern.
local function dsa()
	BOARD = { network = { lan = { ports = { 'lan1', 'lan2', 'lan3', 'lan4' } }, wan = { device = 'wan' } } }
	NETDEVS = { lan1 = true, lan2 = true, lan3 = true, lan4 = true, wan = true, eth0 = true }
	SYS = { lan_ifname = 'lan1 lan2 lan3 lan4', wan_ifname = 'wan' }
end
local function labels(v)
	local t = {}
	for name, label in pairs(portroles.switch_labels(v)) do table.insert(t, name .. '>' .. label) end
	table.sort(t)
	return table.concat(t, ' ')
end
for _, m in ipairs({ { 'tplink,archer-c7-v2', two_cpu, 'eth1' }, { 'tplink,archer-c5-v1', two_cpu, 'eth1' },
		{ 'tplink,archer-c7-v4', one_cpu, 'eth0' }, { 'tplink,archer-c7-v5', one_cpu, 'eth0' }, { 'tplink,archer-a7-v5', one_cpu, 'eth0' } }) do
	local name, setup, dev = m[1], m[2], m[3]
	setup(name)
	u = fresh()
	sp.set_role(u, 'lan1', { 'uplink' }); sp.set_role(u, 'lan2', { 'mesh' }); sp.set_role(u, 'lan3', { 'mesh' })
	local before = u.dump()
	check(name .. ' swconfig: DSA-Skript tut nichts', tostring(sp.to_dsa(u)) .. ' ' .. u.dump(), 'false ' .. before)
	check(name .. ' Mesh vorher', labels(u), dev .. '.12>lan2 ' .. dev .. '.13>lan3')
	dsa()
	check(name .. ' nach DSA', tostring(sp.to_dsa(u)) .. ' ' .. u.dump(),
		'true wan=/wan:uplink lan=/lan:- lan1=lan1:uplink lan2=lan2:mesh lan3=lan3:mesh lan4=lan4:client')
	check(name .. ' DSA: switch_port bleibt', u:get('gluon', 'iface_lan1', 'switch_port'), 'lan1')
	check(name .. ' DSA: zweiter Lauf aendert nichts', sp.to_dsa(u), false)
	check(name .. ' DSA: Mesh gleich', portroles.get_mode(u) .. ' ' .. labels(u), 'separate lan2>lan2 lan3>lan3')
	check(name .. ' DSA: VLAN- und Setup-Skript tun nichts', tostring(sp.is_split(u)) .. tostring((sp.layout(u))), 'falsenil')
	portroles.apply(u, { lan4 = { 'mesh' } })
	check(name .. ' DSA: Seite aendert lan4', u:get_list('gluon', 'iface_lan4', 'role')[1], 'mesh')
	setup(name)
	sp.from_dsa(u)
	check(name .. ' zurueck auf swconfig', vlans(sp.refresh(u)):match('10=') or 'kein client', 'kein client')
	check(name .. ' zurueck, gluon', u.dump(), 'wan=/wan:uplink lan=/lan:- lan1=/wan:uplink lan2=' .. dev .. '.12:mesh lan3=' .. dev .. '.13:mesh lan4=' .. dev .. '.14:mesh')
end

-- WAN defekt, uplink nur an lan1: auf DSA muss daraus lan1 werden
two_cpu('tplink,archer-c7-v2')
u = fresh({ 'client' }, {}); sp.set_role(u, 'lan1', { 'uplink' })
dsa(); sp.to_dsa(u)
check('DSA, uplink ohne WAN', u.dump(), 'wan=/wan:- lan=/lan:- lan1=lan1:uplink lan2=lan2:client lan3=lan3:client lan4=lan4:client')

-- auf DSA zum Teil zur Gruppe zusammengelegt (Liste statt /lan), dann zurueck
u:delete('gluon', 'iface_lan3'); u:delete('gluon', 'iface_lan4')
u:set('gluon', 'iface_lan', 'name', 'lan3 lan4'); u:set('gluon', 'iface_lan', 'role', { 'mesh' })
two_cpu('tplink,archer-c7-v2')
sp.from_dsa(u)
check('zurueck mit Restgruppe', tostring(sp.normalize(u)) .. ' ' .. vlans(sp.refresh(u)), 'false 2=1 6, 10=3 0t, 13=4 0t, 14=5 0t, 15=2 0t')
check('zurueck mit Restgruppe, gluon', u.dump(), 'wan=/wan:- lan=/lan:- lan1=eth1.15:uplink lan2=eth1.10:client lan3=eth1.13:mesh lan4=eth1.14:mesh')
check('zweiter Lauf aendert nichts', sp.from_dsa(u), false)

-- auf DSA von Anfang an nur die Gruppe, Liste ohne eigene Port-Sektion
u = fresh({ 'mesh' }); u:set('gluon', 'iface_lan', 'name', 'lan1 lan2 lan3')
sp.from_dsa(u)
check('zurueck, nur Gruppe', u.dump(), 'wan=/wan:uplink lan=/lan:mesh')

-- nicht geteilt: kein Skript fasst etwas an
u = fresh({ 'mesh' }); dsa()
check('nicht geteilt auf DSA', tostring(sp.to_dsa(u)) .. ' ' .. portroles.get_mode(u) .. ' ' .. u.dump(), 'false isolate wan=/wan:uplink lan=/lan:mesh')

print(fails == 0 and 'alle Tests bestanden' or (fails .. ' Fehler'))
os.exit(fails == 0 and 0 or 1)
