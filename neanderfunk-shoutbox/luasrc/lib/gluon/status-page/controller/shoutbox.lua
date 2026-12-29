-- Menueeintrag "Shoutbox", nur solange der Dienst laeuft und ein Board da ist.
-- Wird bei jedem Aufruf der Statusseite geladen: hier nur eine Datei im RAM lesen.
local f = io.open('/tmp/shoutbox/active')
if not f then return end
local addr = f:read('*l')
f:close()

if not addr or not addr:match('^%[[%x:]+%]:%d+$') then return end

entry({'shoutbox'}, call(function(http)
	http:header('Cache-Control', 'no-cache, no-store, must-revalidate')
	http:redirect('http://' .. addr .. '/')
	http:close()
end), 'Shoutbox', 50)
