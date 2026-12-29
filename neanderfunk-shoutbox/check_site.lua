need_boolean({'shoutbox', 'enabled'}, false)
need_string_array_match({'shoutbox', 'channels'}, '^#[%w%._%-]+/?[%w%-]*/?%d*$', false)
need_boolean({'shoutbox', 'send'}, false)
need_boolean({'shoutbox', 'domain'}, false)
need_boolean({'shoutbox', 'usb'}, false)
need_boolean({'shoutbox', 'need_module'}, false)
need_number({'shoutbox', 'gap'}, false)
need_number({'shoutbox', 'keep'}, false)
need_number({'shoutbox', 'port'}, false)

need_boolean({'shoutbox', 'companion', 'provision'}, false)
need_string({'shoutbox', 'companion', 'name_prefix'}, false)
need_string({'shoutbox', 'companion', 'owner'}, false)
for _, key in ipairs({'freq', 'bw', 'sf', 'cr', 'tx', 'dutycycle', 'path_hash_mode', 'rxdelay'}) do
	need_number({'shoutbox', 'companion', key}, false)
end
need_boolean({'shoutbox', 'companion', 'cad'}, false)
need_string({'shoutbox', 'companion', 'region'}, false)
