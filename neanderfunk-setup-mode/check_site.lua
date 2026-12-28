-- setup_mode.autoexit (alles optional; ohne den Block: an, 86400 s)
need_boolean(in_site({'setup_mode', 'autoexit', 'enabled'}), false)
need_number_range(in_site({'setup_mode', 'autoexit', 'timeout'}), 600, 604800, false)

-- setup_mode.lan (alles optional; ohne den Block: an, 1200 s)
need_boolean(in_site({'setup_mode', 'lan', 'dhcp_client'}), false)
need_number_range(in_site({'setup_mode', 'lan', 'timeout'}), 300, 86400, false)
