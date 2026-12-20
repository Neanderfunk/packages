local util = require 'gluon.util'

package 'neanderfunk-button-bind'

-- Die Seite nur anbieten, wo es wirklich eine Taste zum Belegen gibt.
--
-- Das brauchbare Hardware-Signal ist der Device Tree: Ein Target mit Tasten
-- deklariert sie dort (der COVR-X1860 hat /sys/firmware/devicetree/base/keys
-- mit reset und wps; die x86-VM hat gar keinen Device Tree).
--
-- Zwei Signale, die plausibel aussehen, es aber nicht sind:
--   * /dev/input liegt genau falsch herum. gpio-button-hotplug erzeugt
--     Hotplug-Ereignisse statt Input-Geraeten, der COVR hat also gar keinen
--     Eintrag in /dev/input, waehrend die x86-VM einen "Power Button" und eine
--     AT-Tastatur meldet; keins davon ist eine belegbare WLAN-Taste.
--   * /etc/hotplug.d/button/ wird von Paketen installiert (gluon-setup-mode
--     legt seinen Handler dort ab) und ist auf beiden Knoten byte-gleich.
local function has_buttons()
	for _, pattern in ipairs({
		'/sys/firmware/devicetree/base/*keys*',
		'/sys/firmware/devicetree/base/*button*',
		'/sys/firmware/devicetree/base/*/*keys*',
		'/sys/firmware/devicetree/base/*/*button*',
		-- Sackgasse 2021.1: ar71xx (OpenWrt 19.07) hat keinen Device-Tree;
		-- die Knoepfe kommen dort als Platform-Device gpio-keys(-polled).N
		-- aus den Board-Daten (WR841N v9: gpio-keys-polled.1)
		'/sys/bus/platform/devices/gpio-keys*',
	}) do
		if #util.glob(pattern) > 0 then
			return true
		end
	end
	return false
end

if has_buttons() then
	entry({"admin", "button-bind"}, model("admin/button-bind"), _("Button"), 85)
end
