-- SPDX-License-Identifier: BSD-2-Clause
--
-- Versuchszaehler und Replay-Schutz, nur im RAM (/tmp), siehe D-012.
-- Einfache key=value-Datei, damit weder jsonc noch uci noetig sind und das
-- Modul auf dem Host getestet werden kann.
--
--   target=<key>            worauf sich die Versuche beziehen
--   attempts=<n>
--   first_attempt=<uptime>  Sekunden Uptime beim ersten Versuch
--   last_date=<epoch>       DATE des letzten Manifests, auf das wir
--                           gehandelt haben

local M = {}

M.FILE = '/tmp/nodeplacer.state'

function M.load(path)
	path = path or M.FILE
	local st = { attempts = 0, first_attempt = 0, last_date = 0 }
	local f = io.open(path, 'r')
	if not f then
		return st
	end
	for line in f:lines() do
		local k, v = line:match('^([%w_]+)=(.*)$')
		if k == 'target' then
			st.target = v
		elseif k == 'attempts' or k == 'first_attempt' or k == 'last_date' then
			st[k] = tonumber(v) or 0
		end
	end
	f:close()
	return st
end

function M.save(st, path)
	path = path or M.FILE
	local f = io.open(path, 'w')
	if not f then
		return false
	end
	f:write('target=', st.target or '', '\n')
	f:write('attempts=', st.attempts, '\n')
	f:write('first_attempt=', st.first_attempt, '\n')
	f:write('last_date=', st.last_date, '\n')
	f:close()
	return true
end

-- Ein Manifest wird nur angewandt, wenn es nicht aelter ist als das zuletzt
-- angewandte. Gleich ist erlaubt: Ein Retry nach einem gescheiterten
-- Versuch nutzt dasselbe Manifest.
function M.newer_or_equal(st, date)
	return date >= (st.last_date or 0)
end

-- Anzahl der Versuche, die fuer 'target' im laufenden Fenster schon gemacht
-- wurden. Ein anderes Target oder ein abgelaufenes Fenster beginnt neu.
function M.attempts_in_window(st, target, uptime, window)
	if st.target ~= target then
		return 0
	end
	if uptime - st.first_attempt > window then
		return 0
	end
	return st.attempts
end

function M.record_attempt(st, target, date, uptime, window)
	window = window or (7 * 86400)
	if st.target ~= target or uptime - st.first_attempt > window then
		st.target = target
		st.attempts = 0
		st.first_attempt = uptime
	end
	st.attempts = st.attempts + 1
	st.last_date = date
end

return M
