-- nodeplacer: Pruefung der site.conf
--
-- nodeplacer = {
--   mirrors = { 'http://firmware.example.org/nodeplacer', ... },  -- optional; Vorgabe: Mirrors des Autoupdater-Branches
--   good_signatures = 2,          -- optional; Vorgabe: Threshold des Autoupdater-Branches
--   pubkeys = { '<hex>', ... },   -- optional; Vorgabe: pubkeys des Autoupdater-Branches
--   disable = 0,                  -- optional; Vorgabe 0
--   config_mode = true,           -- optional; Vorgabe true (D-039)
-- }

-- Der ganze Block ist optional (D-042): installiert heisst aktiv, mit
-- Mirrors, Keys und Threshold des Autoupdater-Branches als Vorgaben.
need_string_array_match(in_site({'nodeplacer', 'mirrors'}), '^http://', false)

-- Beides sind optionale Overrides. Von Haus aus wird die Steuerdatei mit
-- Keys und Threshold des Autoupdater-Branches geprueft, auf dem der Knoten
-- laeuft; wer eine Firmware freigeben darf, darf den Knoten also auch
-- verschieben (D-031).
local good_signatures = need_number(in_site({'nodeplacer', 'good_signatures'}), false)

local pubkeys = need_string_array_match(in_site({'nodeplacer', 'pubkeys'}), '^%x+$', false)
if pubkeys and good_signatures then
	need(in_site({'nodeplacer', 'good_signatures'}), function(gs)
		return gs <= #pubkeys
	end, nil, string.format('be less than or equal to the number of public keys (%d)', #pubkeys))
end

alternatives(function()
	need_number_range(in_site({'nodeplacer', 'disable'}), 0, 1, false)
end, function()
	need_boolean(in_site({'nodeplacer', 'disable'}), false)
end)

-- ob der Tab im Config-Mode (Opt-out der Betreibenden) ueberhaupt angelegt wird
need_boolean(in_site({'nodeplacer', 'config_mode'}), false)
