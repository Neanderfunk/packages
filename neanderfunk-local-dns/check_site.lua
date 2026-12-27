-- Nur in der Domain-Datei: die Adressen gehoeren zum Netz der Domain
need_array(in_domain({'neanderfunk_local_dns'}), function(entry)
	-- kleingeschrieben, mit Punkt: ein Name ohne Punkt ginge an der
	-- Suchliste der Clients vorbei
	need_string_match(extend(entry, {'name'}), '^[%l%d][%l%d%-]*%.[%l%d%.%-]*[%l%d]$')
	need_string_match(extend(entry, {'ip4'}), '^%d+%.%d+%.%d+%.%d+$')
	need_string_match(extend(entry, {'ip6'}), '^[%x:]+$', false)
end, false)
