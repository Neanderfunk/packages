local util = require 'gluon.util'

package 'neanderfunk-button-bind'

-- Die Seite nur anbieten, wo es wirklich eine Taste zum Belegen gibt.
--
-- Das brauchbare Hardware-Signal ist der Device Tree: Ein Target mit Tasten
-- deklariert sie dort (der COVR-X1860 hat /sys/firmware/devicetree/base/keys
-- mit reset und wps; die x86-VM hat gar keinen Device Tree).
--
-- Zwei Signale, die plausibel aussehen, es aber nicht sind:
--   * /dev/input liegt genau verkehrt herum. gpio-button-hotplug erzeugt
--     Hotplug-Events statt Input-Devices, der COVR hat also gar keinen
--     Eintrag unter /dev/input, waehrend die x86-VM einen "Power Button" und
--     eine AT-Tastatur meldet, beides keine belegbare WLAN-Taste.
--   * /etc/hotplug.d/button/ installieren Pakete (gluon-setup-mode legt dort
--     seinen Handler ab), und es ist auf beiden Knoten byte-gleich.
local function has_buttons()
	for _, pattern in ipairs({
		'/sys/firmware/devicetree/base/*keys*',
		'/sys/firmware/devicetree/base/*button*',
		'/sys/firmware/devicetree/base/*/*keys*',
		'/sys/firmware/devicetree/base/*/*button*',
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
