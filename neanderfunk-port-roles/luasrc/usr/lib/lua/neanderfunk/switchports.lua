-- SPDX-License-Identifier: BSD-3-Clause
-- SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
--
-- LAN-Ports hinter swconfig einzeln auf uplink, mesh und client, fuer die
-- Archer-C7-Familie. Die VLANs im Switch legt das Upgrade-Skript
-- 025-neanderfunk-switch-ports bei jedem gluon-reconfigure neu an, denn
-- 001-reset-uci verwirft /etc/config/network bei jedem Update.
--
-- Gespeichert ist je LAN-Port eine Sektion in /etc/config/gluon:
--
--   config interface 'iface_lan2'
--           option switch_port 'lan2'   Einstellung: der Port ...
--           list role 'mesh'            ... und seine Rolle (eine oder keine)
--           option name 'eth1.12'       abgeleitet, hier berechnet
--
-- Solange geteilt ist, steht gluon.iface_lan ohne Rolle da. Bekommt es wieder
-- eine, gilt sie, und die Port-Sektionen entfallen.
--
-- VLANs: Das WAN-VLAN aus board.json bleibt und nimmt die uplink-Ports auf
-- (der Chip verbindet sie mit WAN direkt). 10 = alle client-Ports, 10+N = der
-- Mesh-Port lanN, 15 = uplink-Ports, wenn WAN selbst nicht uplink ist. Das
-- LAN-VLAN der Standard-Belegung entfaellt: Es verbindet alle vier LAN-Buchsen im
-- Switch miteinander. Genau das passiert auf einer Firmware ohne dieses Skript;
-- der Knoten selbst hoert die LAN-Ports dann nicht. WAN ist davon getrennt und
-- laeuft weiter; kam das Internet nur ueber einen LAN-Port, ist es weg.
--
-- Stellt OpenWrt ein Modell auf DSA um, traegt 024-neanderfunk-switch-ports-dsa
-- die echten Portnamen ein. switch_port bleibt stehen, damit eine Firmware mit
-- swconfig den Weg zurueck findet. Auf DSA sind die Sektionen gewoehnliche, alles
-- hier ausser all_sections, is_dsa und to_dsa laesst sie dort in Ruhe.

local json = require 'jsonc'
local sysconfig = require 'gluon.sysconfig'
local unistd = require 'posix.unistd'
local util = require 'gluon.util'

local M = {}

M.PORTS = { 'lan1', 'lan2', 'lan3', 'lan4' }

local VID_CLIENT = 10
local VID_MESH = 10 -- plus Portnummer
local VID_UPLINK = 15

-- Switch-Port je Buchse. lan_cpu: CPU-Port und Netdev, ueber die das LAN laeuft.
-- C7 v2 und C5 v1: Die Beschriftung fehlt in board.json, sie stammt aus
-- OpenWrts DSA-Umstellung (openwrt#24011, zurueckgenommen mit #25308).
local ONE_CPU = { lan = { 2, 3, 4, 5 }, wan = 1, lan_cpu = 0, lan_dev = 'eth0' }
local TWO_CPU = { lan = { 2, 3, 4, 5 }, wan = 1, lan_cpu = 0, lan_dev = 'eth1' }
local WR1043 = { lan = { 4, 3, 2, 1 }, wan = 5, lan_cpu = 0, lan_dev = 'eth1', test = true }

local BOARDS = {
	['tplink,archer-c7-v4'] = ONE_CPU,
	['tplink,archer-c7-v5'] = ONE_CPU,
	['tplink,archer-a7-v5'] = ONE_CPU,
	['tplink,archer-c7-v2'] = TWO_CPU,
	['tplink,archer-c5-v1'] = TWO_CPU,
	-- gleicher Aufbau, nur fuer Testgeraete: gluon.port_roles.switch_test='1'
	['tplink,tl-wr1043nd-v2'] = WR1043,
	['tplink,tl-wr1043nd-v3'] = WR1043,
}

local function board_name()
	return util.trim(util.readfile('/tmp/sysinfo/board_name') or '')
end

local function role_list(uci, section)
	return uci:get_list('gluon', section, 'role')
end

--- true, wenn es statt des swconfig-Switches echte Ports lan1..lan4 gibt
function M.is_dsa()
	if (json.load('/etc/board.json') or {}).switch then return false end
	for _, p in ipairs(M.PORTS) do
		if unistd.access('/sys/class/net/' .. p) ~= 0 then return false end
	end
	return true
end

--- Port-Sektionen in der Reihenfolge lan1..lan4 (unbekannte zuletzt), auch auf
--- DSA: { section =, port =, role = {...}, name = }
function M.all_sections(uci)
	local ret = {}
	uci:foreach('gluon', 'interface', function(s)
		if s.switch_port then
			table.insert(ret, {
				section = s['.name'],
				port = tostring(s.switch_port),
				role = role_list(uci, s['.name']),
				name = s.name,
			})
		end
	end)
	table.sort(ret, function(a, b) return a.port < b.port end)
	return ret
end

--- Dasselbe, aber nur hinter swconfig; auf DSA leer
function M.sections(uci)
	return M.is_dsa() and {} or M.all_sections(uci)
end

function M.is_split(uci)
	return #M.sections(uci) > 0
end

--- Standard-Belegung aus board.json, ohne Modellpruefung: { { vlan =, ports =,
--- role = }, ... }, leer ohne switch0
function M.default_vlans()
	local sw = ((json.load('/etc/board.json') or {}).switch or {}).switch0
	local ret = {}
	for vid, r in ipairs(type(sw) == 'table' and type(sw.roles) == 'table' and sw.roles or {}) do
		table.insert(ret, { vlan = vid, ports = util.trim(r.ports or ''), role = r.role })
	end
	return ret
end

--- Aufbau des Switches, wenn das Modell freigegeben ist und board.json genau
--- dazu passt, sonst nil und der Grund. wan_vid/wan_ports: WAN-VLAN, wie
--- config_generate es schreibt.
function M.layout(uci)
	local name = board_name()
	local b = BOARDS[name]
	if not b or (b.test and uci:get('gluon', 'port_roles', 'switch_test') ~= '1') then
		return nil, 'Modell nicht freigegeben (' .. name .. ')'
	end
	local board = json.load('/etc/board.json') or {}
	local sw = (board.switch or {}).switch0
	if type(sw) ~= 'table' or type(sw.ports) ~= 'table' or type(sw.roles) ~= 'table' then
		return nil, 'kein switch0 in board.json'
	end

	local num_of = {}
	for i, num in ipairs(b.lan) do num_of[num] = i end
	local lan, wan, cpu = 0, false, false
	for _, p in ipairs(sw.ports) do
		if p.role == 'lan' then
			local i = num_of[p.num]
			if not i or (p.index and p.index ~= i) then
				return nil, 'LAN-Ports in board.json passen nicht'
			end
			lan = lan + 1
		elseif p.role == 'wan' then
			if p.num ~= b.wan then return nil, 'WAN-Port in board.json passt nicht' end
			wan = true
		elseif p.num == b.lan_cpu and p.device == b.lan_dev then
			cpu = true
		end
	end
	if lan ~= #b.lan or not wan or not cpu then
		return nil, 'Ports in board.json passen nicht'
	end

	local ret = { board = name, lan = b.lan, wan = b.wan, lan_cpu = b.lan_cpu, lan_dev = b.lan_dev }
	for vid, r in ipairs(sw.roles) do
		if r.role == 'wan' and r.device == sysconfig.wan_ifname then
			ret.wan_vid, ret.wan_ports = vid, util.trim(r.ports or '')
		end
	end
	if not ret.wan_ports or ret.wan_ports == '' then
		return nil, 'WAN-VLAN in board.json passt nicht'
	end
	return ret
end

--- Belegung fuer die Sektionen recs berechnen, ohne etwas zu schreiben.
--- Ergebnis: names[section] = name und vlans = { { vlan =, ports = }, ... }
--- oder nil und der Grund.
function M.plan(layout, recs, wan_uplink)
	local names, seen = {}, {}
	local uplink, client, mesh = {}, {}, {}
	for _, r in ipairs(recs) do
		local n = tonumber(r.port:match('^lan(%d)$'))
		local num = n and layout.lan[n]
		if not num then return nil, 'unbekannter Port ' .. r.port end
		if seen[n] then return nil, r.port .. ' steht zweimal da' end
		seen[n] = true
		if #r.role > 1 then
			return nil, r.port .. ' hat mehrere Rollen (' .. table.concat(r.role, '+') .. ')'
		end
		local role = r.role[1]
		local vid = VID_MESH + n
		if role == 'uplink' then
			vid = not wan_uplink and VID_UPLINK or nil
			table.insert(uplink, num)
		elseif role == 'client' then
			vid = VID_CLIENT
			table.insert(client, num)
		elseif role == 'mesh' then
			table.insert(mesh, { vlan = vid, ports = { num } })
		elseif role then
			return nil, r.port .. ': unbekannte Rolle ' .. role
		end
		names[r.section] = vid and (layout.lan_dev .. '.' .. vid) or '/wan'
	end

	local vlans = {}
	local function add(vid, ports)
		table.sort(ports)
		table.insert(vlans, { vlan = vid, ports = table.concat(ports, ' ') .. ' ' .. layout.lan_cpu .. 't' })
	end
	table.sort(uplink)
	local wan_ports = layout.wan_ports
	if wan_uplink and #uplink > 0 then
		wan_ports = table.concat(uplink, ' ') .. ' ' .. wan_ports
	end
	table.insert(vlans, { vlan = layout.wan_vid, ports = wan_ports })
	if #client > 0 then add(VID_CLIENT, client) end
	table.sort(mesh, function(a, b) return a.vlan < b.vlan end)
	for _, m in ipairs(mesh) do add(m.vlan, m.ports) end
	if not wan_uplink and #uplink > 0 then add(VID_UPLINK, uplink) end
	return { names = names, vlans = vlans }
end

function M.wan_uplink(uci)
	return util.contains(role_list(uci, 'iface_wan'), 'uplink') and true or false
end

--- Plan zum jetzigen Stand in gluon, oder nil und der Grund
function M.current_plan(uci)
	local layout, err = M.layout(uci)
	if not layout then return nil, err end
	local plan
	plan, err = M.plan(layout, M.sections(uci), M.wan_uplink(uci))
	if not plan then return nil, err end
	return plan, layout
end

--- Aufteilung aufheben. roles: neue Rolle der Gruppe lan (nil = lassen)
function M.join(uci, roles)
	for _, r in ipairs(M.sections(uci)) do
		uci:delete('gluon', r.section)
	end
	if roles then
		if #roles > 0 then
			uci:set_list('gluon', 'iface_lan', 'role', roles)
		else
			uci:delete('gluon', 'iface_lan', 'role')
		end
	end
end

--- Rueckweg von DSA: Wurden dort Rollen geaendert, stehen echte Portnamen in
--- gluon ("lan4", oder "lan2 lan3" als Rest der Gruppe lan), die es hinter
--- swconfig nicht gibt. Daraus wieder Port-Sektionen machen. Gibt true zurueck,
--- wenn etwas geaendert wurde.
function M.from_dsa(uci)
	if M.is_dsa() or not M.layout(uci) then return false end
	local changed, own = false, {}
	uci:foreach('gluon', 'interface', function(s)
		local port = type(s.name) == 'string' and s.name:match('^%s*(lan%d)%s*$')
		if s['.name'] ~= 'iface_lan' and not s.switch_port and port and util.contains(M.PORTS, port) then
			uci:set('gluon', s['.name'], 'switch_port', port)
			changed = true
		end
	end)
	for _, r in ipairs(M.all_sections(uci)) do own[r.port] = true end

	local group = uci:get('gluon', 'iface_lan', 'name')
	if type(group) ~= 'string' or not group:match('lan%d') then return changed end
	local roles = role_list(uci, 'iface_lan')
	uci:set('gluon', 'iface_lan', 'name', '/lan')
	if next(own) and #roles == 1 then
		for p in group:gmatch('lan%d') do
			if not own[p] and util.contains(M.PORTS, p) and not uci:get('gluon', 'iface_' .. p) then
				uci:section('gluon', 'interface', 'iface_' .. p, { switch_port = p, name = 'none' })
				uci:set_list('gluon', 'iface_' .. p, 'role', roles)
			end
		end
		uci:delete('gluon', 'iface_lan', 'role')
	end
	return true
end

--- Aufraeumen vor dem Berechnen: Hat iface_lan eine Rolle, gilt sie. Stehen
--- alle vier Ports auf client, ist das die normale Gruppe. Gibt true zurueck,
--- wenn die Aufteilung damit aufgehoben ist.
function M.normalize(uci)
	local recs = M.sections(uci)
	if #recs == 0 then return false end
	if #role_list(uci, 'iface_lan') > 0 then
		M.join(uci)
		return true
	end
	local seen, clients = {}, 0
	for _, r in ipairs(recs) do
		if not seen[r.port] and #r.role == 1 and r.role[1] == 'client' then
			clients = clients + 1
		end
		seen[r.port] = true
	end
	if #recs == #M.PORTS and clients == #M.PORTS then
		M.join(uci, { 'client' })
		return true
	end
	return false
end

--- Namen der Port-Sektionen neu schreiben (nach jeder Rollenaenderung, auch
--- der von wan). Gibt den Plan zurueck oder nil und den Grund.
function M.refresh(uci)
	local plan, layout = M.current_plan(uci)
	if not plan then return nil, layout end
	for section, name in pairs(plan.names) do
		uci:set('gluon', section, 'name', name)
	end
	return plan, layout
end

--- Andere Sektionen mit Rolle, die an derselben Leitung zum Switch haengen
--- (von Hand angelegte VLANs): Die vertragen sich nicht mit der Aufteilung.
local function foreign_section(uci, layout)
	local ret
	uci:foreach('gluon', 'interface', function(s)
		local n = s['.name']
		if s.switch_port or n == 'iface_lan' or n == 'iface_wan' or type(s.name) ~= 'string' then return end
		for p in s.name:gmatch('%S+') do
			if p == layout.lan_dev or p:sub(1, #layout.lan_dev + 1) == layout.lan_dev .. '.' then ret = ret or n end
		end
	end)
	return ret
end

--- Rolle eines Ports setzen (roles: Liste mit hoechstens einem Eintrag). Ist
--- die Gruppe noch ganz, bekommen die uebrigen Ports deren Rolle. Schreibt nur
--- in den Cursor. Gibt den Plan zurueck ({} nach dem Aufheben) oder nil und
--- den Grund.
function M.set_role(uci, port, roles)
	local layout, err = M.layout(uci)
	if not layout then return nil, err end
	if not util.contains(M.PORTS, port) then return nil, 'unbekannter Port ' .. port end
	local foreign = foreign_section(uci, layout)
	if foreign then
		return nil, 'gluon.' .. foreign .. ' benutzt den Switch schon, erst diese Sektion entfernen'
	end

	local recs = M.sections(uci)
	local group = role_list(uci, 'iface_lan')
	if #recs == 0 and #group > 1 then
		return nil, 'lan hat mehrere Rollen (' .. table.concat(group, '+') .. '), erst auf eine setzen'
	end
	if #recs > 0 and #group > 0 then
		M.join(uci)
		recs = {}
	end
	local have = {}
	for _, r in ipairs(recs) do have[r.port] = r.section end
	for _, p in ipairs(M.PORTS) do
		local section = have[p]
		local role = group
		if not section then
			section = 'iface_' .. p
			if uci:get('gluon', section) then
				return nil, 'gluon.' .. section .. ' gibt es schon ohne switch_port'
			end
			-- name sofort: Ohne ihn bricht Gluons get_role_interfaces ab
			uci:section('gluon', 'interface', section, {
				switch_port = p,
				name = layout.lan_dev .. '.' .. (VID_MESH + tonumber(p:match('%d'))),
				batadv_hop_penalty = uci:get('gluon', 'iface_lan', 'batadv_hop_penalty'),
			})
		end
		if p == port then role = roles end
		if p == port or not have[p] then
			if #role > 0 then
				uci:set_list('gluon', section, 'role', role)
			else
				uci:delete('gluon', section, 'role')
			end
		end
	end
	uci:delete('gluon', 'iface_lan', 'role')
	if M.normalize(uci) then return {} end
	return M.refresh(uci)
end

--- Wechsel auf DSA: Namen auf die echten Ports umschreiben, auch bei uplink
--- ("/wan" meint dort nur noch den WAN-Port). Gibt true zurueck, wenn etwas
--- geaendert wurde.
function M.to_dsa(uci)
	if not M.is_dsa() then return false end
	local changed = false
	for _, r in ipairs(M.all_sections(uci)) do
		if r.name ~= r.port and util.contains(M.PORTS, r.port) then
			uci:set('gluon', r.section, 'name', r.port)
			changed = true
		end
	end
	return changed
end

--- switch-Abschnitt als uci-Datei, fuer "swconfig dev switch0 load <datei>"
function M.default_config()
	local out = {
		"config switch", "\toption name 'switch0'", "\toption reset '1'", "\toption enable_vlan '1'", '',
	}
	for _, v in ipairs(M.default_vlans()) do
		table.insert(out, 'config switch_vlan')
		table.insert(out, "\toption device 'switch0'")
		table.insert(out, "\toption vlan '" .. v.vlan .. "'")
		table.insert(out, "\toption ports '" .. v.ports .. "'")
		table.insert(out, '')
	end
	return table.concat(out, '\n')
end

return M
