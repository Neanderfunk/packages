-- Alles optional: Setzt eine Site nichts, gelten die Defaults in
-- /usr/sbin/wifi-blackout. Die alte Schreibweise ath9kblackout wird zur
-- Laufzeit weiter gelesen, eine nicht migrierte Site funktioniert also
-- weiter.
need_number(in_site({'wifi_blackout','blackoutwait'}), false)
need_number(in_site({'wifi_blackout','resetwait'}), false)
need_number(in_site({'wifi_blackout','stepsize'}), false)
