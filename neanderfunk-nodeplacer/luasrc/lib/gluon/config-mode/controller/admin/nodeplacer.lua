-- SPDX-License-Identifier: BSD-2-Clause
-- SPDX-FileCopyrightText: 2026 Neanderfunk / Eulenfunk

package 'neanderfunk-nodeplacer'

local site = require 'gluon.site'

-- Communities, die den Tab in "Erweiterte Einstellungen" gar nicht wollen,
-- koennen ihn in der site.conf abschalten (nodeplacer.config_mode = false);
-- im Default wird er gezeigt. Das muss ein Schalter in der site.conf sein,
-- keiner in Kconfig zur Build-Zeit, denn gluon-web-admin ist so oder so
-- eine harte Dependency dieses Pakets (siehe docs/DECISIONS.md D-039).
if site.nodeplacer.config_mode(true) then
	-- "Automatische Updates" (gluon-web-autoupdater) steht mit Gewicht 80
	-- auf derselben Seite "admin" ("Erweiterte Einstellungen"); nodeplacer
	-- ist eng verwandt und folgt deshalb direkt danach.
	entry({"admin", "nodeplacer"}, model("admin/nodeplacer"), _("Nodeplacer"), 85)
end
