-- Host-Test fuer 821-neanderfunk-local-dns mit Attrappen fuer gluon.site und
-- simple-uci. Aufruf aus dem Paketverzeichnis: lua5.1 tests/upgrade_test.lua

local store

local function run(entries)
	package.loaded['gluon.site'] = {neanderfunk_local_dns = function(default)
		return entries or default
	end}
	package.loaded['simple-uci'] = {cursor = function()
		return {
			get_first = function() return store.dnsmasq and 'dnsmasq' end,
			get_list = function(_, _, s, o)
				local v = store[s][o]
				return type(v) == 'table' and v or {v}
			end,
			set = function(_, _, s, o, v)
				if type(v) == 'table' and #v == 0 then v = nil end
				store[s][o] = v
			end,
			section = function(_, _, _, name, values) store[name] = values end,
			delete_all = function(_, _, _, f)
				for name, s in pairs(store) do
					if name ~= 'dnsmasq' then
						s['.name'] = name
						if f(s) then store[name] = nil end
					end
				end
			end,
			save = function() end,
		}
	end}
	dofile('luasrc/lib/gluon/upgrade/821-neanderfunk-local-dns')
end

local function dump()
	local out = {}
	for name, s in pairs(store) do
		if name ~= 'dnsmasq' then
			table.insert(out, name .. '=' .. s.name .. '@' .. s.ip)
		end
	end
	table.sort(out)
	local v = store.dnsmasq and store.dnsmasq.server or {}
	return table.concat(out, ' ') .. ' | ' .. table.concat(type(v) == 'table' and v or {v}, ' ')
end

local fails = 0
local function check(what, want)
	if dump() ~= want then
		print(('FAIL %s:\n  ist  %s\n  soll %s'):format(what, dump(), want))
		fails = fails + 1
	end
end

local nn = 'nextnode4_1=nextnode@10.0.0.1'
local a = {{name = 'a.ffnef', ip4 = '10.39.0.80'}}
local b = {{name = 'b.ffnef', ip4 = '10.10.0.80', ip6 = 'fd00::80'}, {name = 'c.ffnef', ip4 = '10.10.0.81'}}

local function reset() store = {dnsmasq = {server = {'::ac1'}}, nextnode4_1 = {name = 'nextnode', ip = '10.0.0.1'}} end

reset()
run(nil); check('ohne Schluessel unveraendert', nn .. ' | ::ac1')
run(a); check('ein Name', nn .. ' nf_local_dns4_1=a.ffnef@10.39.0.80 | ::ac1 /a.ffnef/')
run(a); check('zweiter Lauf, nichts doppelt', nn .. ' nf_local_dns4_1=a.ffnef@10.39.0.80 | ::ac1 /a.ffnef/')
run(b); check('andere Domain, ip6, zwei Namen',
	nn .. ' nf_local_dns4_1=b.ffnef@10.10.0.80 nf_local_dns4_2=c.ffnef@10.10.0.81 nf_local_dns6_1=b.ffnef@fd00::80 | ::ac1 /b.ffnef/ /c.ffnef/')
run(nil); check('Domain ohne Schluessel, alles weg', nn .. ' | ::ac1')

store.dnsmasq.server = nil
run(a); check('ohne dns.servers', nn .. ' nf_local_dns4_1=a.ffnef@10.39.0.80 | /a.ffnef/')
run(nil); check('ohne dns.servers, wieder weg', nn .. ' | ')

reset(); store.dnsmasq.server = '::ac1'
run(a); check('server als einzelne Option', nn .. ' nf_local_dns4_1=a.ffnef@10.39.0.80 | ::ac1 /a.ffnef/')

store = {}
run(a); check('kein dnsmasq', ' | ')

if fails > 0 then os.exit(1) end
print('ok')
