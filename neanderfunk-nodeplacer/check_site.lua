-- nodeplacer: Pruefung der site.conf
--
-- nodeplacer = {
--   mirrors = { 'http://firmware.example.org/nodeplacer', ... },  -- optional; Default: Mirrors des Autoupdater-Branches
--   good_signatures = 2,          -- optional; Default: Threshold des Autoupdater-Branches
--   pubkeys = { '<hex>', ... },   -- optional; Default: Pubkeys des Autoupdater-Branches
--   disable = 0,                  -- optional; Default 0
--   config_mode = true,           -- optional; Default true (D-039)
-- }

-- Der ganze Block ist optional (D-042): Installiert heisst aktiv, mit
-- Mirrors, Keys und Threshold des Autoupdater-Branches als Defaults.
-- mirrors kann auch pro Domain gesetzt werden (ein Multidomain-Image
-- erreicht den Mirror jeder Domain unter deren eigenem ULA). 510-nodeplacer
-- liest sie ueber gluon.site, also Site und aktive Domain zusammengefuehrt,
-- bei jedem gluon-reconfigure; ein Domainwechsel nimmt sie also mit.
need_string_array_match(in_domain({'nodeplacer', 'mirrors'}), '^http://', false)

-- Beides sind optionale Overrides. Im Default wird die Steuerdatei mit den
-- Keys und dem Threshold des Autoupdater-Branches geprueft, auf dem der
-- Knoten laeuft: Wer eine Firmware freigeben darf, darf den Knoten auch
-- verschieben (D-031). Seit D-045 duerfen beide auch in einer Domain-Datei
-- stehen (weder in_site noch in_domain): Eine Domain mit eigenem Key, etwa
-- die Halteverbots-Defaultdomain 25_hvb, laesst sich dann allein mit diesem
-- Key verlassen. Eine Liste aus der Domain ersetzt zur Laufzeit die Liste
-- der Site als Ganzes (libgluonutil fuehrt nur Objekte zusammen). In der
-- Domain gesetzt ist der Threshold eine Obergrenze, und nur die Methode
-- 'domain' wird akzeptiert (D-045, durchgesetzt von 510-nodeplacer und
-- nodeplacer).
local good_signatures = need_number({'nodeplacer', 'good_signatures'}, false)

local pubkeys = need_string_array_match({'nodeplacer', 'pubkeys'}, '^%x+$', false)
if pubkeys and good_signatures then
	need({'nodeplacer', 'good_signatures'}, function(gs)
		return gs <= #pubkeys
	end, nil, string.format('be less than or equal to the number of public keys (%d)', #pubkeys))
end

alternatives(function()
	need_number_range(in_site({'nodeplacer', 'disable'}), 0, 1, false)
end, function()
	need_boolean(in_site({'nodeplacer', 'disable'}), false)
end)

-- ob der Config-Mode-Tab (Widerspruch durch Betreibende) ueberhaupt
-- registriert wird
need_boolean(in_site({'nodeplacer', 'config_mode'}), false)
