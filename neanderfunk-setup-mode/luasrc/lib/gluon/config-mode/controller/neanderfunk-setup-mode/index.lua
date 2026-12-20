-- SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
-- SPDX-License-Identifier: BSD-3-Clause
--
-- Legt das Einseiten-Setup auf {"wizard"} (und damit auf {}, das darauf
-- verweist).
--
-- Das klappt wegen der Ladereihenfolge: Der Dispatcher laedt
-- controller/*.lua, dann controller/*/*.lua, jeweils nach posix.glob
-- sortiert, und "neanderfunk-setup-mode/" sortiert hinter "admin/" und
-- "gluon-config-mode/". entry() auf einem vorhandenen Pfad ersetzt dessen
-- Ziel. Aendert sich die Reihenfolge einmal, kommt einfach Gluons Wizard
-- zurueck; nichts geht kaputt.

package 'neanderfunk-setup-mode'

local setup = require 'neanderfunk.setup-mode'

local scan = setup.scan()

if scan.wizard then
	scan.links = {}

	-- Die Formulare aus "Erweiterte Einstellungen" stehen jetzt auf der
	-- Setup-Seite. Ihre uebrigen Seiten (Info, Firmware aktualisieren,
	-- ...) ruecken ins obere Menue, mit demselben Ziel, Paket und
	-- Upload-Handler. Die alten Adressen unter admin/ funktionieren weiter.
	local admin = node('admin')
	if admin then
		for _, p in ipairs(scan.pages) do
			local n = node('admin', p.name)
			if n and n.target and not node(p.name) then
				local c = entry({p.name}, n.target, n.title, 10 + (n.order or 90))
				c.pkg = n.pkg
				c.filehandler = n.filehandler
				table.insert(scan.links, {name = p.name, title = n.title, pkg = n.pkg})
			end
		end
		admin.hidden = true
	end

	entry({'wizard'}, call(setup.run, scan), _('Setup'), 5)
end
