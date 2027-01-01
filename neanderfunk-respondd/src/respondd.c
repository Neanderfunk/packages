/* SPDX-FileCopyrightText: 2026, adorfer/Neanderfunk */
/* SPDX-License-Identifier: BSD-3-Clause */

/*
 * respondd-Modul fuer Werte, die die Neanderfunk-Statusseite und nodestatus
 * zusaetzlich zu Gluons eigenem respondd zeigen. Alles unter dem Schluessel
 * "neanderfunk", Datenvertrag in der README.
 *
 * Billig bleiben: die Statusseite fragt statistics alle 3 s ab, dazu Karte und
 * Yanic. Nur sysfs, /proc, ein ioctl je Ethernet-Port und nl80211 ueber
 * libiwinfo - kein Prozessstart, kein ubus.
 *
 * Nicht hier hinein: Adressen aus dem Uplink-/WAN-Netz des Aufstellers.
 * respondd ist meshweit abfragbar und landet auf oeffentlichen Karten.
 *
 * Klassen, nach wie schnell sich ein Wert aendert (Tabelle in der README):
 *
 *   statisch nach dem Boot  CPU-Modell, BIOS, Flash-Groesse, swconfig-CPU-Ports.
 *                           Einmal gelesen und im Modul gehalten - der
 *                           respondd-Prozess lebt so lange wie der Boot.
 *                           Steht in nodeinfo.
 *   mittel                  je Radio Kanal, HT-Modus, SSID, TX-Leistung, Land,
 *                           Mesh. Aendert sich durch ACS, ssid-changer,
 *                           Eingriffe. WIRELESS_TTL Sekunden gecacht.
 *                           Steht in statistics.
 *                           Temperaturen (SoC, WLAN-Chips): TEMP_TTL Sekunden,
 *                           weil mt76 dafuer die WLAN-Firmware fragt.
 *   langsam                 Speicherdruck (MemAvailable, Refaults, Forks,
 *                           zram): Zaehler fuer Raten ueber Minuten.
 *                           SYSTEM_TTL Sekunden gecacht. Steht in statistics.
 *   schnell                 Ethernet je Port (Link, Speed, Duplex) und die
 *                           ssid-changer-Buchfuehrung. Bei jeder Abfrage aus
 *                           sysfs bzw. /tmp; das ioctl fuer "possible" nur,
 *                           wenn sich die Geschwindigkeit eines Ports geaendert
 *                           hat. Steht in statistics.
 *
 * preserve_channels ist Konfiguration: nodeinfo, bei jeder nodeinfo-Abfrage
 * gelesen (die kommt selten).
 */

#include <respondd.h>

#include <dirent.h>
#include <limits.h>
#include <errno.h>
#include <net/if.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/klog.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>

#include <arpa/inet.h>
#include <linux/ethtool.h>
#include <linux/sockios.h>

#include <iwinfo.h>
#include <json-c/json.h>

#include <batadv-genl.h>


/* --- Helfer ---------------------------------------------------------------- */

/* Erste Zeile einer Datei ohne Zeilenende und ohne Rand-Leerzeichen. */
static bool read_line(const char *path, char *buf, size_t len) {
	FILE *f = fopen(path, "r");
	if (!f)
		return false;
	bool ok = fgets(buf, len, f) != NULL;
	fclose(f);
	if (!ok)
		return false;

	char *start = buf;
	while (*start == ' ' || *start == '\t')
		start++;
	size_t l = strlen(start);
	while (l && (start[l-1] == '\n' || start[l-1] == '\r' || start[l-1] == ' ' || start[l-1] == '\t'))
		start[--l] = 0;
	if (start != buf)
		memmove(buf, start, l + 1);
	return true;
}

static bool read_ll(const char *path, long long *val) {
	char buf[64];
	if (!read_line(path, buf, sizeof(buf)))
		return false;
	char *end;
	errno = 0;
	long long v = strtoll(buf, &end, 10);
	if (errno || end == buf)
		return false;
	*val = v;
	return true;
}

/*
 * Zahl hinter "<key>" in einer Datei mit Zeilen "<key> <zahl>" (/proc/vmstat,
 * /proc/stat) oder "<key>: <zahl> kB" (/proc/meminfo). Der Schluessel muss
 * ganz passen: "workingset_refault" trifft nicht "workingset_refault_file".
 */
static bool read_field(const char *path, const char *key, long long *val) {
	char line[256];
	size_t klen = strlen(key);
	bool found = false;
	FILE *f = fopen(path, "r");
	if (!f)
		return false;
	while (fgets(line, sizeof(line), f)) {
		if (strncmp(line, key, klen) || (line[klen] != ' ' && line[klen] != ':'))
			continue;
		char *p = line + klen;
		while (*p == ':' || *p == ' ' || *p == '\t')
			p++;
		char *end;
		errno = 0;
		long long v = strtoll(p, &end, 10);
		if (!errno && end != p) {
			*val = v;
			found = true;
		}
		break;
	}
	fclose(f);
	return found;
}

static bool exists(const char *path) {
	return access(path, F_OK) == 0;
}

static time_t now_monotonic(void) {
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return ts.tv_sec;
}

static bool netdev_has(const char *ifname, const char *entry) {
	char path[128];
	snprintf(path, sizeof(path), "/sys/class/net/%s/%s", ifname, entry);
	return exists(path);
}


/* --- nodeinfo: feste Hardware-Werte -------------------------------------- */

/*
 * CPU-Modell aus /proc/cpuinfo: "model name" (x86, manche ARM), sonst
 * "cpu model" (MIPS, etwa "MIPS 1004Kc V2.15"). Die aarch64-Targets haben
 * keines von beiden, dann "".
 */
static struct json_object * get_cpu_model(void) {
	char line[256], model_name[256] = "", cpu_model[256] = "";
	FILE *f = fopen("/proc/cpuinfo", "r");
	if (f) {
		while (fgets(line, sizeof(line), f)) {
			char *colon = strchr(line, ':');
			if (!colon)
				continue;
			char *val = colon + 1;
			while (*val == ' ' || *val == '\t')
				val++;
			val[strcspn(val, "\n")] = 0;
			if (!model_name[0] && !strncmp(line, "model name", 10))
				snprintf(model_name, sizeof(model_name), "%s", val);
			else if (!cpu_model[0] && !strncmp(line, "cpu model", 9))
				snprintf(cpu_model, sizeof(cpu_model), "%s", val);
		}
		fclose(f);
	}
	return json_object_new_string(model_name[0] ? model_name : cpu_model);
}

/* BIOS aus DMI - nur auf x86, sonst leere Strings. */
static struct json_object * get_bios(void) {
	char vendor[128] = "", version[128] = "";
	if (!read_line("/sys/class/dmi/id/bios_vendor", vendor, sizeof(vendor)))
		vendor[0] = 0;
	if (!read_line("/sys/class/dmi/id/bios_version", version, sizeof(version)))
		version[0] = 0;

	struct json_object *ret = json_object_new_object();
	json_object_object_add(ret, "vendor", json_object_new_string(vendor));
	json_object_object_add(ret, "version", json_object_new_string(version));
	return ret;
}

/*
 * Groesse des Datentraegers, von dem gebootet wurde: das Blockgeraet hinter
 * /rom (squashfs), bei einer Partition deren Platte. Bytes, 0 wenn unbekannt.
 * Das ist die Groesse der Platte bzw. virtuellen Disk, nicht die des Images:
 * eine 1-GiB-Disk mit 126-MB-Image ergibt 1 GiB.
 */
static long long get_boot_disk_bytes(void) {
	char line[512], devno[32] = "";
	FILE *f = fopen("/proc/self/mountinfo", "r");
	if (!f)
		return 0;
	while (fgets(line, sizeof(line), f)) {
		char mnt[64], dev[32];
		/* <id> <parent> <major:minor> <root> <mountpoint> ... */
		if (sscanf(line, "%*s %*s %31s %*s %63s", dev, mnt) == 2 && !strcmp(mnt, "/rom")) {
			snprintf(devno, sizeof(devno), "%s", dev);
			break;
		}
	}
	fclose(f);
	if (!devno[0] || !strncmp(devno, "0:", 2))
		return 0;

	char link[64], path[PATH_MAX], sizefile[PATH_MAX + 16];
	snprintf(link, sizeof(link), "/sys/dev/block/%s", devno);
	if (!realpath(link, path))
		return 0;

	/* Partition: die Platte ist das Verzeichnis darueber */
	snprintf(sizefile, sizeof(sizefile), "%s/partition", path);
	if (exists(sizefile)) {
		char *slash = strrchr(path, '/');
		if (!slash)
			return 0;
		*slash = 0;
	}

	long long sectors;
	snprintf(sizefile, sizeof(sizefile), "%s/size", path);
	if (!read_ll(sizefile, &sectors) || sectors <= 0)
		return 0;
	return sectors * 512;
}

/*
 * Groesse der Flash-Chips laut Kernel beim Proben, in Bytes; 0 wenn nicht
 * gefunden. Die Chipgroesse steht nirgends in sysfs, und die MTD-Partitionen
 * decken den Chip nicht immer ab: der Cudy WR3000S hat 128 MiB SPI-NAND,
 * OpenWrt legt aber nur Partitionen bis knapp 70 MiB an. Erkannt werden
 *   spi-nor spi0.0: w25q128 (16384 Kbytes)
 *   spi-nand spi0.0: 128 MiB, block size: ...
 *   nand: 128 MiB, SLC, erase size: ...
 * Bei mehreren Chips zaehlt der groesste.
 */
static long long read_flash_chip_from_klog(void) {
	int len = klogctl(10, NULL, 0);		/* SYSLOG_ACTION_SIZE_BUFFER */
	if (len <= 0)
		return 0;
	char *buf = malloc(len + 1);
	if (!buf)
		return 0;
	len = klogctl(3, buf, len);		/* SYSLOG_ACTION_READ_ALL */
	if (len <= 0) {
		free(buf);
		return 0;
	}
	buf[len] = 0;

	long long best = 0;
	for (char *line = strtok(buf, "\n"); line; line = strtok(NULL, "\n")) {
		long long v = 0;
		char *p;
		if ((strstr(line, "spi-nor") || strstr(line, "m25p80")) && (p = strstr(line, " Kbytes)"))) {
			while (p > line && p[-1] >= '0' && p[-1] <= '9')
				p--;
			v = atoll(p) * 1024;
		} else if ((p = strstr(line, "spi-nand")) || (p = strstr(line, "nand: "))) {
			char *mib = strstr(p, " MiB,");
			if (mib) {
				while (mib > p && mib[-1] >= '0' && mib[-1] <= '9')
					mib--;
				v = atoll(mib) * 1024 * 1024;
			}
		}
		if (v > best)
			best = v;
	}
	free(buf);
	return best;
}

/*
 * Die Probe-Meldung steht nur kurz nach dem Boot sicher im Kernel-Puffer.
 * Startet respondd spaeter neu (Absturz, Paketupdate), kann sie verschwunden
 * sein, und der Wert fiele still auf das Partitionsende zurueck (Cudy: 128 ->
 * 70 MiB). Deshalb wird der gefundene Wert in /tmp (RAM, bis zum Reboot)
 * abgelegt und beim naechsten Laden zuerst dort nachgesehen.
 */
#define FLASH_CHIP_CACHE "/tmp/neanderfunk-respondd-flash"

static long long get_flash_chip_bytes(void) {
	long long v;
	if (read_ll(FLASH_CHIP_CACHE, &v) && v > 0)
		return v;

	v = read_flash_chip_from_klog();
	if (v > 0) {
		FILE *f = fopen(FLASH_CHIP_CACHE ".new", "w");
		if (f) {
			bool ok = fprintf(f, "%lld\n", v) > 0;
			ok = !fclose(f) && ok;
			if (!ok || rename(FLASH_CHIP_CACHE ".new", FLASH_CHIP_CACHE))
				unlink(FLASH_CHIP_CACHE ".new");
		}
	}
	return v;
}

/*
 * Groesse des Dauerspeichers in Bytes - der Hardware im Geraet, nicht was
 * das OS davon nutzt (Entscheidungsgrundlage, wie "capable" ein Geraet ist):
 *  - die Flash-Chips laut Kernel (siehe oben),
 *  - sonst MTD: das groesste Partitionsende (offset + size),
 *    wie statuspage-hwdetails.patch - nicht die Summe, weil Verkettungen wie
 *    "ubi" auf der COVR-X1860 bereits gezaehlte Bereiche noch einmal enthalten.
 *  - sonst (x86, virtio, SATA, eMMC): der Boot-Datentraeger, siehe oben. Das
 *    groesste Blockgeraet, wie im Patch, koennte eine zweite Platte oder ein
 *    USB-Stick sein; es bleibt nur der Rueckfall.
 *  - unbekannt: 0.
 */
static long long get_flash_bytes(void) {
	long long total = get_flash_chip_bytes();
	char path[64];

	if (total > 0)
		return total;

	for (int i = 0; ; i++) {
		long long size, offset = 0;
		snprintf(path, sizeof(path), "/sys/class/mtd/mtd%d/size", i);
		if (!read_ll(path, &size))
			break;
		snprintf(path, sizeof(path), "/sys/class/mtd/mtd%d/offset", i);
		if (!read_ll(path, &offset))
			offset = 0;
		if (offset + size > total)
			total = offset + size;
	}
	if (total > 0)
		return total;

	total = get_boot_disk_bytes();
	if (total > 0)
		return total;

	FILE *f = fopen("/proc/partitions", "r");
	if (!f)
		return 0;
	char line[256];
	while (fgets(line, sizeof(line), f)) {
		unsigned long long blocks;
		char name[64];
		if (sscanf(line, " %*u %*u %llu %63s", &blocks, name) != 2)
			continue;
		if (!strncmp(name, "loop", 4) || !strncmp(name, "ram", 3))
			continue;
		if ((long long)(blocks * 1024) > total)
			total = blocks * 1024;
	}
	fclose(f);
	return total;
}

/*
 * Nicht ueber libuci: uci_load() laedt immer das ganze Paket, und in
 * /etc/config/gluon steht seit Gluon 2025.1 auch gluon.wireless.private_key,
 * der Schluessel des privaten WLANs. Der soll nie im Speicher dieses Daemons
 * landen, der im Mesh auf Anfragen antwortet (01.10.2026). "uci get"
 * in einem eigenen Prozess liefert nur den einen Wert zurueck. Kostet einen
 * fork, aber nur je nodeinfo-Abfrage, und die cacht respondd 5 Minuten.
 */
static bool get_preserve_channels(void) {
	char v[8] = "";
	FILE *f = popen("uci -q get gluon.wireless.preserve_channels", "r");
	if (!f)
		return false;
	if (!fgets(v, sizeof(v), f))
		v[0] = 0;
	pclose(f);
	v[strcspn(v, "\n")] = 0;
	/* Absichtlich genau "1": Gluon liest diesen Key mit get_bool von
	 * simple-uci, das nur "1" kennt (200-wireless, gluon.wireless).
	 * true/yes/on hier zu akzeptieren, meldete Kanaele als behalten, die
	 * Gluon beim naechsten Update zuruecksetzt. */
	return !strcmp(v, "1");
}

/*
 * Statisch nach dem Boot: einmal ermitteln, danach nur noch kopieren. Schon
 * beim Laden des Moduls, also kurz nach dem Boot - dann steht die
 * Probe-Meldung des Flash-Chips sicher noch im Kernel-Puffer.
 */
static struct json_object *hardware_cache;

static void build_hardware_cache(void) {
	if (hardware_cache)
		return;
	hardware_cache = json_object_new_object();
	json_object_object_add(hardware_cache, "cpu_model", get_cpu_model());
	json_object_object_add(hardware_cache, "flash", json_object_new_int64(get_flash_bytes()));
	json_object_object_add(hardware_cache, "bios", get_bios());
}

__attribute__((constructor)) static void module_init(void) {
	build_hardware_cache();
}

static struct json_object * respondd_provider_nodeinfo(void) {
	build_hardware_cache();
	struct json_object *hardware = NULL;
	if (json_object_deep_copy(hardware_cache, &hardware, NULL))
		hardware = json_object_new_object();

	struct json_object *wireless = json_object_new_object();
	json_object_object_add(wireless, "preserve_channels", json_object_new_boolean(get_preserve_channels()));

	struct json_object *nf = json_object_new_object();
	json_object_object_add(nf, "hardware", hardware);
	json_object_object_add(nf, "wireless", wireless);

	struct json_object *ret = json_object_new_object();
	json_object_object_add(ret, "neanderfunk", nf);
	return ret;
}


/* --- statistics: Radios ---------------------------------------------------- */

static const char * htmode_name(int mode) {
	for (int i = 0; i < IWINFO_HTMODE_COUNT; i++) {
		if (mode == (1 << i))
			return IWINFO_HTMODE_NAMES[i];
	}
	return "";
}

static bool netdev_up(const char *ifname) {
	char path[128], buf[32];
	snprintf(path, sizeof(path), "/sys/class/net/%s/operstate", ifname);
	return read_line(path, buf, sizeof(buf)) && !strcmp(buf, "up");
}

/*
 * Je Radio, was tatsaechlich laeuft, nicht was konfiguriert ist: Kanal und
 * HT-Modus aendern sich zur Laufzeit (ACS bei channel=auto), die SSID schaltet
 * der ssid-changer auf die Offline-SSID. Gluon benennt die Interfaces nach dem
 * Radio: client<N>, mesh<N>, owe<N> und wl-wan<N> gehoeren zu radio<N>. Ein
 * Radio erscheint, sobald eines davon existiert; Kanal, HT-Modus, Leistung und
 * Land kommen vom Client-AP, sonst vom Mesh-, OWE- oder privaten Interface.
 */
#define WIRELESS_TTL 10

static struct json_object * collect_wireless(void) {
	struct json_object *ret = json_object_new_object();

	for (int i = 0; i < 4; i++) {
		char client[IFNAMSIZ], mesh[IFNAMSIZ], radio[16], owe[IFNAMSIZ], wan[IFNAMSIZ];
		snprintf(client, sizeof(client), "client%d", i);
		snprintf(mesh, sizeof(mesh), "mesh%d", i);
		snprintf(radio, sizeof(radio), "radio%d", i);
		snprintf(owe, sizeof(owe), "owe%d", i);
		snprintf(wan, sizeof(wan), "wl-wan%d", i);

		bool has_client = netdev_has(client, "");
		bool has_mesh = netdev_has(mesh, "");
		bool has_owe = netdev_has(owe, "") && netdev_up(owe);
		bool has_wan = netdev_has(wan, "") && netdev_up(wan);
		/* auch ein Radio nur mit privatem WLAN (Rolle "private" ohne
		 * "client") erscheint, sonst bliebe seine Zeile auf der
		 * Statusseite leer */
		if (!has_client && !has_mesh && !has_owe && !has_wan)
			continue;

		const char *dev = has_client ? client : has_mesh ? mesh : has_owe ? owe : wan;
		const struct iwinfo_ops *iw = iwinfo_backend(dev);

		int channel = 0, htmode = -1, txpower = 0;
		char ssid[IWINFO_ESSID_MAX_SIZE + 1] = "";
		char country[8] = "";

		if (iw) {
			if (iw->channel(dev, &channel))
				channel = 0;
			if (iw->htmode(dev, &htmode))
				htmode = -1;
			if (iw->txpower(dev, &txpower))
				txpower = 0;
			if (iw->country(dev, country))
				country[0] = 0;
			country[2] = 0;
			if (has_client && iw->ssid(client, ssid))
				ssid[0] = 0;
		}

		/*
		 * SSID des OWE-BSS (oweN), per nl80211 vom laufenden Interface; leer,
		 * wenn es fehlt oder nicht laeuft (abgeschaltet, auch durch ap-timer
		 * oder ssid-changer).
		 *
		 * Vom privaten WLAN (wl-wanN) nur, OB es laeuft - keine SSID: die
		 * respondd-Daten holen Karte und Kollektoren ab, und die SSID eines
		 * privaten WLANs verraet oft Name oder Adresse des Betreibers
		 * (01.10.2026). Die Statusseite zeigt sie lokal. Die
		 * Zugangsdaten liest dieses Modul ohnehin nie, auch nicht in den
		 * Speicher.
		 */
		char owe_ssid[IWINFO_ESSID_MAX_SIZE + 1] = "";
		if (has_owe) {
			const struct iwinfo_ops *iwo = iwinfo_backend(owe);
			if (!iwo || iwo->ssid(owe, owe_ssid))
				owe_ssid[0] = 0;
		}

		struct json_object *r = json_object_new_object();
		json_object_object_add(r, "channel", json_object_new_int(channel));
		json_object_object_add(r, "htmode", json_object_new_string(htmode_name(htmode)));
		json_object_object_add(r, "ssid", json_object_new_string(ssid));
		json_object_object_add(r, "owe_ssid", json_object_new_string(owe_ssid));
		json_object_object_add(r, "private", json_object_new_boolean(has_wan));
		json_object_object_add(r, "txpower", json_object_new_int(txpower));
		json_object_object_add(r, "country", json_object_new_string(country));
		json_object_object_add(r, "mesh", json_object_new_boolean(has_mesh && netdev_up(mesh)));
		json_object_object_add(ret, radio, r);
	}

	iwinfo_finish();
	return ret;
}

/* mittel: hoechstens alle WIRELESS_TTL Sekunden neu ueber nl80211 */
static struct json_object * get_wireless(void) {
	static struct json_object *cache;
	static time_t stamp;
	time_t now = now_monotonic();

	if (!cache || now - stamp >= WIRELESS_TTL) {
		if (cache)
			json_object_put(cache);
		cache = collect_wireless();
		stamp = now;
	}

	struct json_object *ret = NULL;
	if (json_object_deep_copy(cache, &ret, NULL))
		ret = json_object_new_object();
	return ret;
}


/* --- statistics: ssid-changer --------------------------------------------- */

/*
 * Buchfuehrung von neanderfunk-ssid-changer in /tmp. Fehlt eine Datei, ist
 * das Paket nicht installiert oder hat seit dem Boot noch nicht gezaehlt -
 * dann fehlt das ganze Objekt.
 */
static struct json_object * get_ssid_changer(void) {
	long long offline, switches, losses;
	if (!read_ll("/tmp/ssid-changer-offline", &offline) ||
	    !read_ll("/tmp/ssid-changer-offline-switches", &switches) ||
	    !read_ll("/tmp/ssid-changer-gateway-losses", &losses))
		return NULL;

	struct json_object *ret = json_object_new_object();
	json_object_object_add(ret, "offline", json_object_new_int(offline ? 1 : 0));
	json_object_object_add(ret, "switches", json_object_new_int64(switches));
	json_object_object_add(ret, "gateway_losses", json_object_new_int64(losses));
	return ret;
}


/* --- statistics: Speicherdruck ------------------------------------------- */

/*
 * Woran man einen Knoten erkennt, dem der Speicher ausgeht (Archer C25 mit
 * 64 MB, 12.09.2026): Gluons memory-Werte bzw. das Verhaeltnis daraus bleiben
 * flach, ob er thrasht oder nicht. Deutlich sind:
 *  - refault_file: Seiten aus dem Page-Cache, die kurz nach dem Verdraengen
 *    wieder gebraucht wurden - jeder Programmstart kommt dann aus dem Flash.
 *    C25 gesund 36 pro Stunde, beim Thrashen tausende pro Minute.
 *  - forks: Prozessstarts; Skript-Stuerme (modprobe-Sturm, tunneldigger-
 *    Schleife) liegen bei ~1000 pro Minute.
 * Beides Zaehler seit dem Boot, die Rate rechnet die Auswertung. Dazu
 * MemAvailable absolut (das Verhaeltnis taeuscht zwischen 64 und 128 MB) und
 * zram. Alles kB, wie Gluons memory. Nur /proc und sysfs, und hoechstens
 * alle SYSTEM_TTL Sekunden: fuer eine Rate ueber Minuten reicht das, die
 * Statusseite fragt dagegen alle 3 s.
 */
#define SYSTEM_TTL 60

static struct json_object * get_zram(void) {
	long long size = 0, data = 0, ram = 0;
	char buf[256];

	/* mm_stat: orig_data_size compr_data_size mem_used_total ... (Bytes) */
	if (read_ll("/sys/block/zram0/disksize", &size) && size > 0 &&
	    read_line("/sys/block/zram0/mm_stat", buf, sizeof(buf)) &&
	    sscanf(buf, "%lld %*d %lld", &data, &ram) != 2)
		data = ram = 0;

	struct json_object *ret = json_object_new_object();
	json_object_object_add(ret, "size", json_object_new_int64(size / 1024));
	json_object_object_add(ret, "data", json_object_new_int64(data / 1024));
	json_object_object_add(ret, "ram", json_object_new_int64(ram / 1024));
	return ret;
}

static struct json_object * collect_system(void) {
	long long avail = 0, refault = 0, forks = 0;

	read_field("/proc/meminfo", "MemAvailable", &avail);
	/* vor Linux 5.9 hiess es workingset_refault und zaehlte auch Anon-Seiten */
	if (!read_field("/proc/vmstat", "workingset_refault_file", &refault))
		read_field("/proc/vmstat", "workingset_refault", &refault);
	read_field("/proc/stat", "processes", &forks);

	struct json_object *ret = json_object_new_object();
	json_object_object_add(ret, "mem_available", json_object_new_int64(avail));
	json_object_object_add(ret, "refault_file", json_object_new_int64(refault));
	json_object_object_add(ret, "forks", json_object_new_int64(forks));
	json_object_object_add(ret, "zram", get_zram());
	return ret;
}

static struct json_object * get_system(void) {
	static struct json_object *cache;
	static time_t stamp;
	time_t now = now_monotonic();

	if (!cache || now - stamp >= SYSTEM_TTL) {
		if (cache)
			json_object_put(cache);
		cache = collect_system();
		stamp = now;
	}

	struct json_object *ret = NULL;
	if (json_object_deep_copy(cache, &ret, NULL))
		ret = json_object_new_object();
	return ret;
}


/* --- statistics: Temperaturen --------------------------------------------- */

/*
 * Was die Hardware an Temperaturen hergibt, in Grad Celsius mit einer
 * Nachkommastelle, Schluessel = Sensor:
 *
 *  - Thermal-Zonen (/sys/class/thermal/thermal_zone*): der Name aus "type".
 *    Die Zone des SoC (type mit "cpu" oder "soc", x86_pkg_temp) heisst
 *    immer "soc", damit Statusseite und nodestatus einen festen Pfad haben.
 *  - hwmon (/sys/class/hwmon/hwmon*): der Name aus "name", z. B.
 *    mt7915_phy0. Hat ein Chip mehrere Fuehler (coretemp je Kern), zaehlt
 *    der hoechste. coretemp/k10temp/k8temp werden zu "soc", wenn keine Zone
 *    das schon ist. Ein hwmon, der nur eine Thermal-Zone spiegelt (MT798x:
 *    cpu_thermal -> thermal_zone0), faellt weg.
 *
 * Gueltig ist -40 ... +150 C (14.09.2026). Aussenknoten haben im
 * Winter Minusgrade (auch x86 in Kisten); ein laufender SoC ist zwar immer
 * deutlich waermer als die Umgebung, -40 C ist aber die Untergrenze
 * industrieller Bauteile und laesst Luft. In der Sonne werden SoCs heiss; ueber
 * ~125 C schaltet die Hardware ab, bis 150 bleibt ein Knoten kurz davor noch
 * sichtbar. Genau 0 (Milligrad) gilt als Fehlerwert: ein laufender Chip ist
 * nie exakt 0 C warm, die MT7915 des NWA50AX Pro liefert aber zwischendurch
 * genau 0 (und 491000) statt ihrer ~70 C. Werte ab 2^31 sind
 * als vorzeichenbehaftete 32-Bit-Zahl gemeint (Treiber, die Minusgrade so
 * ausgeben). Gesehen am 14.09.2026: k8temp auf einem FUTRO S550 liefert
 * 4294918296, also -49 C (drinnen Unsinn, fliegt raus), die MT7915 eines
 * NWA50AX Pro in einer Testinstallation 491000.
 *
 * mt76 fragt die Temperatur bei jedem Lesen bei der WLAN-Firmware ab (MCU-
 * Kommando). Deshalb nur alle TEMP_TTL Sekunden und nicht bei jeder Abfrage
 * der Statusseite. Ohne einen einzigen Sensor fehlt der Schluessel ganz.
 */
#define TEMP_TTL 10
#define TEMP_MIN_MC (-40000)
#define TEMP_MAX_MC 150000

/* Milligrad lesen; ein als unsigned ausgegebener 32-Bit-Minuswert wird
 * zurueckgerechnet (4294918296 -> -49000) */
static bool temp_read(const char *path, long long *mc) {
	long long v;
	if (!read_ll(path, &v))
		return false;
	if (v >= 2147483648LL && v <= 4294967295LL)
		v -= 4294967296LL;
	*mc = v;
	return true;
}

static bool temp_plausible(long long mc) {
	return mc != 0 && mc >= TEMP_MIN_MC && mc <= TEMP_MAX_MC;
}

/* Milligrad -> Zahl mit einer Nachkommastelle, auch so serialisiert */
static struct json_object * temp_value(long long mc) {
	char buf[16];
	/* kaufmaennisch runden, auch unter null; |mc| <= 150000 passt in int */
	int d = (int)((mc < 0 ? mc - 50 : mc + 50) / 100);
	int a = d < 0 ? -d : d;
	snprintf(buf, sizeof(buf), "%s%d.%d", d < 0 ? "-" : "", a / 10, a % 10);
	return json_object_new_double_s((double)d / 10.0, buf);
}

/* Schluessel eindeutig machen: "acpitz", "acpitz_1", ... */
static void temp_add(struct json_object *obj, const char *name, long long mc) {
	char key[64];
	snprintf(key, sizeof(key), "%s", name);
	for (int i = 1; json_object_object_get_ex(obj, key, NULL) && i < 16; i++)
		snprintf(key, sizeof(key), "%s_%d", name, i);
	json_object_object_add(obj, key, temp_value(mc));
}

static bool temp_is_soc_zone(const char *type) {
	return strstr(type, "cpu") || strstr(type, "soc") || !strcmp(type, "x86_pkg_temp");
}

static bool temp_is_soc_hwmon(const char *name) {
	return !strcmp(name, "coretemp") || !strcmp(name, "k10temp") || !strcmp(name, "k8temp");
}

static struct json_object * collect_temperature(void) {
	struct json_object *ret = json_object_new_object();
	bool have_soc = false;
	char path[PATH_MAX], type[64];
	struct dirent *de;
	long long mc;
	DIR *d;

	if ((d = opendir("/sys/class/thermal"))) {
		while ((de = readdir(d))) {
			if (strncmp(de->d_name, "thermal_zone", 12))
				continue;
			snprintf(path, sizeof(path), "/sys/class/thermal/%s/type", de->d_name);
			if (!read_line(path, type, sizeof(type)))
				continue;
			snprintf(path, sizeof(path), "/sys/class/thermal/%s/temp", de->d_name);
			if (!temp_read(path, &mc) || !temp_plausible(mc))
				continue;
			if (!have_soc && temp_is_soc_zone(type)) {
				json_object_object_add(ret, "soc", temp_value(mc));
				have_soc = true;
			} else {
				temp_add(ret, type, mc);
			}
		}
		closedir(d);
	}

	if ((d = opendir("/sys/class/hwmon"))) {
		while ((de = readdir(d))) {
			if (de->d_name[0] == '.')
				continue;

			/* Spiegel einer Thermal-Zone: device zeigt auf thermal_zoneN */
			char link[PATH_MAX];
			snprintf(path, sizeof(path), "/sys/class/hwmon/%s/device", de->d_name);
			ssize_t l = readlink(path, link, sizeof(link) - 1);
			if (l > 0) {
				link[l] = 0;
				const char *base = strrchr(link, '/');
				if (!strncmp(base ? base + 1 : link, "thermal_zone", 12))
					continue;
			}

			snprintf(path, sizeof(path), "/sys/class/hwmon/%s/name", de->d_name);
			if (!read_line(path, type, sizeof(type)))
				continue;

			long long best = 0;
			bool found = false;
			for (int i = 1; i <= 32; i++) {
				snprintf(path, sizeof(path), "/sys/class/hwmon/%s/temp%d_input", de->d_name, i);
				if (!temp_read(path, &mc)) {
					/* coretemp beginnt bei temp1 (Package) oder temp2 */
					if (i > 2)
						break;
					continue;
				}
				if (temp_plausible(mc) && (!found || mc > best)) {
					best = mc;
					found = true;
				}
			}
			if (!found)
				continue;

			if (!have_soc && temp_is_soc_hwmon(type)) {
				json_object_object_add(ret, "soc", temp_value(best));
				have_soc = true;
			} else {
				temp_add(ret, type, best);
			}
		}
		closedir(d);
	}

	if (json_object_object_length(ret) == 0) {
		json_object_put(ret);
		return NULL;
	}
	return ret;
}

/* NULL, wenn es keinen Sensor gibt */
static struct json_object * get_temperature(void) {
	static struct json_object *cache;
	static time_t stamp;
	static bool valid;
	time_t now = now_monotonic();

	if (!valid || now - stamp >= TEMP_TTL) {
		if (cache)
			json_object_put(cache);
		cache = collect_temperature();
		stamp = now;
		valid = true;
	}

	if (!cache)
		return NULL;
	struct json_object *ret = NULL;
	if (json_object_deep_copy(cache, &ret, NULL))
		return NULL;
	return ret;
}


/* --- statistics: ddhcpd und IPv4 der Clients ------------------------------ */

/*
 * ddhcpd (Paket neanderfunk-ddhcpd) ueber seinen Control-Socket: ein Byte
 * DDHCPCTL_SUMMARY, zurueck kommen Zeilen "Schluessel Wert" und je vergebener
 * Lease "leased <mac>" (Neanderfunk/ddhcpd, ddhcpdctl -m). Kein Prozessstart.
 *
 * Ohne Paket fehlt "ddhcpd" ganz. Antwortet der Daemon nicht (aus, Domain
 * ohne ddhcpd, Neustart), steht dort nur "running": false - keine Nullen,
 * die wie Messwerte aussaehen (Absprache mit der Karte, 06.11.2026).
 *
 * leases.away: eigene LEASED-Leases, deren Client gerade nicht lokal haengt,
 * also nicht in der Forwarding-Tabelle von br-client an einem anderen Port als
 * bat0 steht. Momentaufnahme. Die Tabelle vergisst einen Client nach 300 s
 * Stille (Bridge-Ageing); ein stiller Client zaehlt dann auch als "away".
 *
 * DDHCPD_TTL Sekunden gecacht: die Statusseite fragt alle 3 s, der Daemon
 * ist single-threaded und soll DHCP beantworten.
 */
#define DDHCPD_TTL 10
#define DDHCPD_SUMMARY_CMD 8

#ifndef DDHCPD_BIN
#define DDHCPD_BIN "/usr/sbin/ddhcpd"
#endif
#ifndef DDHCPD_CTL
#define DDHCPD_CTL "/tmp/ddhcpd_ctl"
#endif
#ifndef NF_BR_CLIENT
#define NF_BR_CLIENT "br-client"
#endif
#ifndef NF_BAT_IF
#define NF_BAT_IF "bat0"
#endif

#define MAX_LEASED 1024

struct ddhcpd_summary {
	long long v[32];
	bool have[32];
	unsigned char leased[MAX_LEASED][6];
	int n_leased;
};

static const char *const ddhcpd_keys[] = {
	"learning",
	"blocks_total", "blocks_free", "blocks_ours", "blocks_claiming", "blocks_foreign",
	"blocks_releasing",
	"leases_total", "leases_leased", "leases_offered", "leases_free",
	"roaming_in", "roaming_out", "roaming_ack_sent", "roaming_ack_received",
	"roaming_nak_sent", "roaming_nak_received",
	"dhcp_discover", "dhcp_offer", "dhcp_request", "dhcp_ack", "dhcp_nak",
	"dhcp_release", "dhcp_inform",
	"conflicts_won", "conflicts_lost", "conflicts_handover_ack", "conflicts_handover_nak",
	NULL,
};

static int ddhcpd_key(const char *key) {
	for (int i = 0; ddhcpd_keys[i]; i++)
		if (!strcmp(ddhcpd_keys[i], key))
			return i;
	return -1;
}

static bool ddhcpd_query(struct ddhcpd_summary *sum) {
	int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
	if (fd < 0)
		return false;

	struct timeval tv = { .tv_sec = 1 };
	setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
	setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));

	struct sockaddr_un addr = { .sun_family = AF_UNIX };
	strncpy(addr.sun_path, DDHCPD_CTL, sizeof(addr.sun_path) - 1);

	unsigned char cmd = DDHCPD_SUMMARY_CMD;
	if (connect(fd, (struct sockaddr *)&addr, sizeof(addr)) < 0 ||
	    send(fd, &cmd, 1, MSG_NOSIGNAL) != 1) {
		close(fd);
		return false;
	}

	FILE *f = fdopen(fd, "r");
	if (!f) {
		close(fd);
		return false;
	}

	memset(sum, 0, sizeof(*sum));
	bool any = false;
	char line[128], key[64], val[64];
	while (fgets(line, sizeof(line), f)) {
		if (sscanf(line, "%63s %63s", key, val) != 2)
			continue;
		if (!strcmp(key, "leased")) {
			unsigned int m[6];
			if (sum->n_leased < MAX_LEASED &&
			    sscanf(val, "%x:%x:%x:%x:%x:%x", &m[0], &m[1], &m[2], &m[3], &m[4], &m[5]) == 6) {
				for (int i = 0; i < 6; i++)
					sum->leased[sum->n_leased][i] = (unsigned char)m[i];
				sum->n_leased++;
			}
			continue;
		}
		int k = ddhcpd_key(key);
		if (k < 0)
			continue;
		sum->v[k] = strtoll(val, NULL, 10);
		sum->have[k] = true;
		any = true;
	}
	fclose(f);
	return any;
}

/* Bridge-Port von bat0 in br-client, -1 ohne. sysfs schreibt ihn hex ("0x2"). */
static int bat_port_no(void) {
	char buf[32];
	if (!read_line("/sys/class/net/" NF_BAT_IF "/brport/port_no", buf, sizeof(buf)))
		return -1;
	char *end;
	errno = 0;
	long port = strtol(buf, &end, 0);
	if (errno || end == buf)
		return -1;
	return (int)port;
}

/*
 * MACs der Geraete, die gerade lokal an br-client haengen: die
 * Forwarding-Tabelle (brforward, struct __fdb_entry aus linux/if_bridge.h,
 * 16 Byte je Eintrag) ohne eigene Adressen und ohne den Port bat0. Ein
 * Client faellt nach 300 s Stille heraus (Bridge-Ageing).
 */
#define MAX_LOCAL 512

static int local_macs(unsigned char (*macs)[6], int max) {
	int n = 0, bat = bat_port_no();

	FILE *f = fopen("/sys/class/net/" NF_BR_CLIENT "/brforward", "rb");
	if (!f)
		return 0;

	unsigned char e[16];
	while (n < max && fread(e, sizeof(e), 1, f) == 1) {
		int port = e[6] | (e[12] << 8);
		if (e[7] /* is_local */ || port == bat || (e[0] & 1) /* Multicast */)
			continue;
		bool dup = false;
		for (int i = 0; i < n && !dup; i++)
			dup = !memcmp(macs[i], e, 6);
		if (!dup)
			memcpy(macs[n++], e, 6);
	}
	fclose(f);
	return n;
}

static bool mac_in(const unsigned char (*macs)[6], int n, const unsigned char *mac) {
	for (int i = 0; i < n; i++)
		if (!memcmp(macs[i], mac, 6))
			return true;
	return false;
}

/* Wie viele der vergebenen MACs stehen nicht lokal in br-client. */
static long long ddhcpd_away(const struct ddhcpd_summary *sum) {
	if (!sum->n_leased)
		return 0;

	static unsigned char macs[MAX_LOCAL][6];
	int n = local_macs(macs, MAX_LOCAL);

	long long away = 0;
	for (int i = 0; i < sum->n_leased; i++)
		if (!mac_in((const unsigned char (*)[6])macs, n, sum->leased[i]))
			away++;
	return away;
}

static void ddhcpd_add(struct json_object *obj, const struct ddhcpd_summary *sum,
		       const char *name, const char *key) {
	int k = ddhcpd_key(key);
	if (k >= 0 && sum->have[k])
		json_object_object_add(obj, name, json_object_new_int64(sum->v[k]));
}

/* letzte Antwort des Daemons, auch fuer clients_ipv4 (eigene Leases) */
static struct ddhcpd_summary ddhcpd_sum;
static bool ddhcpd_sum_ok;

static struct json_object * collect_ddhcpd(void) {
	struct json_object *ret = json_object_new_object();

	ddhcpd_sum_ok = ddhcpd_query(&ddhcpd_sum);
	if (!ddhcpd_sum_ok) {
		json_object_object_add(ret, "running", json_object_new_boolean(false));
		return ret;
	}

	json_object_object_add(ret, "running", json_object_new_boolean(true));
	int k = ddhcpd_key("learning");
	bool learning = ddhcpd_sum.have[k] && ddhcpd_sum.v[k] != 0;
	if (ddhcpd_sum.have[k])
		json_object_object_add(ret, "learning", json_object_new_boolean(learning));

	/*
	 * In der Lernphase ist die Blocktabelle noch unvollstaendig: frei, im
	 * Claim und fremd sind dann unbekannt und fehlen, statt die Domain kurz
	 * leer aussehen zu lassen (Wunsch der Karte, 06.11.2026). total und ours
	 * weiss der Knoten auch dann.
	 */
	struct json_object *blocks = json_object_new_object();
	ddhcpd_add(blocks, &ddhcpd_sum, "total", "blocks_total");
	ddhcpd_add(blocks, &ddhcpd_sum, "ours", "blocks_ours");
	if (!learning) {
		ddhcpd_add(blocks, &ddhcpd_sum, "free", "blocks_free");
		ddhcpd_add(blocks, &ddhcpd_sum, "claiming", "blocks_claiming");
		ddhcpd_add(blocks, &ddhcpd_sum, "foreign", "blocks_foreign");
		ddhcpd_add(blocks, &ddhcpd_sum, "releasing", "blocks_releasing");
	}
	json_object_object_add(ret, "blocks", blocks);

	struct json_object *leases = json_object_new_object();
	ddhcpd_add(leases, &ddhcpd_sum, "total", "leases_total");
	ddhcpd_add(leases, &ddhcpd_sum, "leased", "leases_leased");
	ddhcpd_add(leases, &ddhcpd_sum, "offered", "leases_offered");
	ddhcpd_add(leases, &ddhcpd_sum, "free", "leases_free");
	json_object_object_add(leases, "away", json_object_new_int64(ddhcpd_away(&ddhcpd_sum)));
	json_object_object_add(ret, "leases", leases);

	/* Zaehler gibt es nur, wenn ddhcpd mit DDHCPD_STATISTICS gebaut ist */
	if (ddhcpd_sum.have[ddhcpd_key("roaming_in")]) {
		struct json_object *roaming = json_object_new_object();
		ddhcpd_add(roaming, &ddhcpd_sum, "in", "roaming_in");
		ddhcpd_add(roaming, &ddhcpd_sum, "out", "roaming_out");
		ddhcpd_add(roaming, &ddhcpd_sum, "ack_sent", "roaming_ack_sent");
		ddhcpd_add(roaming, &ddhcpd_sum, "ack_received", "roaming_ack_received");
		ddhcpd_add(roaming, &ddhcpd_sum, "nak_sent", "roaming_nak_sent");
		ddhcpd_add(roaming, &ddhcpd_sum, "nak_received", "roaming_nak_received");
		json_object_object_add(ret, "roaming", roaming);

		struct json_object *dhcp = json_object_new_object();
		ddhcpd_add(dhcp, &ddhcpd_sum, "discover", "dhcp_discover");
		ddhcpd_add(dhcp, &ddhcpd_sum, "offer", "dhcp_offer");
		ddhcpd_add(dhcp, &ddhcpd_sum, "request", "dhcp_request");
		ddhcpd_add(dhcp, &ddhcpd_sum, "ack", "dhcp_ack");
		ddhcpd_add(dhcp, &ddhcpd_sum, "nak", "dhcp_nak");
		ddhcpd_add(dhcp, &ddhcpd_sum, "release", "dhcp_release");
		ddhcpd_add(dhcp, &ddhcpd_sum, "inform", "dhcp_inform");
		json_object_object_add(ret, "dhcp", dhcp);
	}

	/* Blockkonflikte nach Inselbetrieb, Zaehler (Neanderfunk/ddhcpd ab 5f3090a) */
	if (ddhcpd_sum.have[ddhcpd_key("conflicts_won")]) {
		struct json_object *conflicts = json_object_new_object();
		ddhcpd_add(conflicts, &ddhcpd_sum, "won", "conflicts_won");
		ddhcpd_add(conflicts, &ddhcpd_sum, "lost", "conflicts_lost");
		ddhcpd_add(conflicts, &ddhcpd_sum, "handover_ack", "conflicts_handover_ack");
		ddhcpd_add(conflicts, &ddhcpd_sum, "handover_nak", "conflicts_handover_nak");
		json_object_object_add(ret, "conflicts", conflicts);
	}

	return ret;
}

/* NULL, wenn das Paket nicht installiert ist */
static struct json_object * get_ddhcpd(void) {
	static struct json_object *cache;
	static time_t stamp;

	if (!exists(DDHCPD_BIN))
		return NULL;

	time_t now = now_monotonic();
	if (!cache || now - stamp >= DDHCPD_TTL) {
		if (cache)
			json_object_put(cache);
		cache = collect_ddhcpd();
		stamp = now;
	}

	struct json_object *ret = NULL;
	if (json_object_deep_copy(cache, &ret, NULL))
		return NULL;
	return ret;
}


/*
 * Lokale Clients mit IPv4. "Lokal" heisst dasselbe wie bei clients.total von
 * Gluon (gluon-mesh-batman-adv, respondd-statistics.c): Eintrag in der
 * lokalen Uebersetzungstabelle von batman-adv, ohne NOPURGE (eigene
 * Adressen), last_seen hoechstens 60 s. clients_ipv4 ist damit eine
 * Teilmenge von clients.total. (Die Bridge-Tabelle waere grosszuegiger: sie
 * frischt auch bei Verkehr nur mit dem Knoten auf, etwa DHCP-Renew an
 * local-node, der nie in bat0 geht.) Die IPv4 dazu kommt aus
 *  - dem DAT-Cache von batman-adv: bat0 liest die ARP-Pakete der Clients mit,
 *    auch die an den Supernode als Router; Eintraege leben 5 Minuten. Der
 *    Cache enthaelt auch fremde Clients (verteilte Tabelle), daher der Filter
 *    auf lokale MACs;
 *  - der ARP-Tabelle des Knotens (Clients, die den next_node ansprechen);
 *  - den eigenen ddhcpd-Leases ("leased <mac>"), auch ohne ARP-Verkehr.
 * Bis 11/2026 zaehlte hier nur die ARP-Tabelle an local-node: das verfehlte
 * Clients, die den next_node nicht ansprechen, und zaehlte fremde Eintraege
 * mit.
 *
 * "ddhcpd": davon mit einer Adresse in ddhcpd.range der aktiven Domain oder
 * mit einer eigenen Lease, der Rest kommt vom DHCP-Server des Supernodes.
 * Ohne ddhcpd.range und ohne Daemon ist ddhcpd 0.
 *
 * Die Domain kommt per "uci -q get gluon.core.domain" aus einem eigenen
 * Prozess, nicht ueber libuci/libgluonutil: die laden das ganze Paket gluon
 * samt gluon.wireless.private_key (siehe preserve_channels). Gelesen nur alle
 * RANGE_TTL Sekunden; die Domain wechselt nur mit einem Reconfigure.
 */
#define RANGE_TTL 600

#ifndef NF_PROC_ARP
#define NF_PROC_ARP "/proc/net/arp"
#endif
#ifndef NF_SITE_JSON
#define NF_SITE_JSON "/lib/gluon/site.json"
#endif
#ifndef NF_DOMAINS_DIR
#define NF_DOMAINS_DIR "/lib/gluon/domains"
#endif

static const char * json_range(struct json_object *conf) {
	struct json_object *d, *r;
	if (conf && json_object_object_get_ex(conf, "ddhcpd", &d) &&
	    json_object_object_get_ex(d, "range", &r) &&
	    json_object_is_type(r, json_type_string))
		return json_object_get_string(r);
	return NULL;
}

/* false ohne Bereich */
static bool load_ddhcpd_range(uint32_t *net, uint32_t *mask) {
	char range[64] = "";
	struct json_object *site = json_object_from_file(NF_SITE_JSON);
	struct json_object *domain = NULL;

	if (exists(NF_DOMAINS_DIR "/")) {
		char code[64] = "";
		FILE *f = popen("uci -q get gluon.core.domain", "r");
		if (f) {
			if (!fgets(code, sizeof(code), f))
				code[0] = 0;
			pclose(f);
		}
		code[strcspn(code, "\n")] = 0;
		if (code[0] && !strchr(code, '/')) {
			char path[PATH_MAX];
			snprintf(path, sizeof(path), NF_DOMAINS_DIR "/%s.json", code);
			domain = json_object_from_file(path);
		}
	}

	/* die Domain geht vor, wie in Gluons merge */
	const char *r = json_range(domain);
	if (!r)
		r = json_range(site);
	if (r)
		snprintf(range, sizeof(range), "%s", r);

	if (domain)
		json_object_put(domain);
	if (site)
		json_object_put(site);

	char *slash = strchr(range, '/');
	if (!slash)
		return false;
	*slash = 0;
	int len = atoi(slash + 1);
	struct in_addr a;
	if (len < 0 || len > 32 || inet_pton(AF_INET, range, &a) != 1)
		return false;

	*mask = len ? htonl(0xffffffffu << (32 - len)) : 0;
	*net = a.s_addr & *mask;
	return true;
}

#define CLIENTS4_TTL 10
/* ms, wie MAX_INACTIVITY in gluon-mesh-batman-adv */
#define CLIENTS4_ACTIVE 60000

struct client4 {
	unsigned char mac[6];
	bool ipv4, ddhcpd;
};

struct client4_set {
	struct batadv_nlquery_opts query_opts;
	struct client4 c[MAX_LOCAL];
	int n;
	bool have_range;
	uint32_t net, mask;
};

/* ip in Netzwerk-Byteordnung */
static void client4_mark(struct client4_set *set, const unsigned char *mac, uint32_t ip) {
	for (int i = 0; i < set->n; i++) {
		if (memcmp(set->c[i].mac, mac, 6))
			continue;
		set->c[i].ipv4 = true;
		if (set->have_range && (ip & set->mask) == set->net)
			set->c[i].ddhcpd = true;
		return;
	}
}

static int client4_parse_tt(struct nl_msg *msg, void *arg) {
	static const enum batadv_nl_attrs mandatory[] = {
		BATADV_ATTR_TT_ADDRESS,
		BATADV_ATTR_TT_FLAGS,
		/* fehlt nur bei NOPURGE-Eintraegen, die ohnehin wegfallen */
		BATADV_ATTR_LAST_SEEN_MSECS,
	};
	struct nlattr *attrs[BATADV_ATTR_MAX + 1];
	struct nlmsghdr *nlh = nlmsg_hdr(msg);
	struct batadv_nlquery_opts *query_opts = arg;
	struct client4_set *set = batadv_container_of(query_opts, struct client4_set, query_opts);

	if (!genlmsg_valid_hdr(nlh, 0))
		return NL_OK;

	struct genlmsghdr *ghdr = nlmsg_data(nlh);
	if (ghdr->cmd != BATADV_CMD_GET_TRANSTABLE_LOCAL)
		return NL_OK;

	if (nla_parse(attrs, BATADV_ATTR_MAX, genlmsg_attrdata(ghdr, 0),
		      genlmsg_len(ghdr), batadv_genl_policy))
		return NL_OK;

	if (batadv_genl_missing_attrs(attrs, mandatory, BATADV_ARRAY_SIZE(mandatory)))
		return NL_OK;

	if (nla_get_u32(attrs[BATADV_ATTR_TT_FLAGS]) & BATADV_TT_CLIENT_NOPURGE)
		return NL_OK;
	if (nla_get_u32(attrs[BATADV_ATTR_LAST_SEEN_MSECS]) > CLIENTS4_ACTIVE)
		return NL_OK;

	const unsigned char *mac = nla_data(attrs[BATADV_ATTR_TT_ADDRESS]);
	for (int i = 0; i < set->n; i++)
		if (!memcmp(set->c[i].mac, mac, 6))
			return NL_OK; /* je VLAN ein Eintrag */
	if (set->n < MAX_LOCAL)
		memcpy(set->c[set->n++].mac, mac, 6);
	return NL_OK;
}

static int client4_parse_dat(struct nl_msg *msg, void *arg) {
	static const enum batadv_nl_attrs mandatory[] = {
		BATADV_ATTR_DAT_CACHE_IP4ADDRESS,
		BATADV_ATTR_DAT_CACHE_HWADDRESS,
	};
	struct nlattr *attrs[BATADV_ATTR_MAX + 1];
	struct nlmsghdr *nlh = nlmsg_hdr(msg);
	struct batadv_nlquery_opts *query_opts = arg;
	struct client4_set *set = batadv_container_of(query_opts, struct client4_set, query_opts);

	if (!genlmsg_valid_hdr(nlh, 0))
		return NL_OK;

	struct genlmsghdr *ghdr = nlmsg_data(nlh);
	if (ghdr->cmd != BATADV_CMD_GET_DAT_CACHE)
		return NL_OK;

	if (nla_parse(attrs, BATADV_ATTR_MAX, genlmsg_attrdata(ghdr, 0),
		      genlmsg_len(ghdr), batadv_genl_policy))
		return NL_OK;

	if (batadv_genl_missing_attrs(attrs, mandatory, BATADV_ARRAY_SIZE(mandatory)))
		return NL_OK;

	/* wie batctl dc: der Wert ist schon in Netzwerk-Byteordnung */
	client4_mark(set, nla_data(attrs[BATADV_ATTR_DAT_CACHE_HWADDRESS]),
		     nla_get_u32(attrs[BATADV_ATTR_DAT_CACHE_IP4ADDRESS]));
	return NL_OK;
}

static void client4_arp(struct client4_set *set) {
	FILE *f = fopen(NF_PROC_ARP, "r");
	if (!f)
		return;

	char line[256], ip[64], hw[64];
	unsigned int flags, m[6];
	while (fgets(line, sizeof(line), f)) {
		/* IP address  HW type  Flags  HW address  Mask  Device */
		if (sscanf(line, "%63s %*s %x %63s", ip, &flags, hw) != 3 ||
		    !(flags & 0x2 /* ATF_COM */) ||
		    sscanf(hw, "%x:%x:%x:%x:%x:%x", &m[0], &m[1], &m[2], &m[3], &m[4], &m[5]) != 6)
			continue;
		struct in_addr a;
		if (inet_pton(AF_INET, ip, &a) != 1)
			continue;
		unsigned char mac[6];
		for (int i = 0; i < 6; i++)
			mac[i] = (unsigned char)m[i];
		client4_mark(set, mac, a.s_addr);
	}
	fclose(f);
}

static struct json_object * get_clients_ipv4(void) {
	static time_t range_stamp, stamp;
	static bool range_loaded, have_range, counted;
	static uint32_t net, mask;
	static long long total, in_ddhcpd;
	static struct client4_set set;
	time_t now = now_monotonic();

	if (!range_loaded || now - range_stamp >= RANGE_TTL) {
		have_range = load_ddhcpd_range(&net, &mask);
		range_stamp = now;
		range_loaded = true;
	}

	if (!counted || now - stamp >= CLIENTS4_TTL) {
		memset(&set, 0, sizeof(set));
		set.have_range = have_range;
		set.net = net;
		set.mask = mask;
		batadv_genl_query(NF_BAT_IF, BATADV_CMD_GET_TRANSTABLE_LOCAL,
				  client4_parse_tt, NLM_F_DUMP, &set.query_opts);

		if (set.n) {
			batadv_genl_query(NF_BAT_IF, BATADV_CMD_GET_DAT_CACHE,
					  client4_parse_dat, NLM_F_DUMP, &set.query_opts);
			client4_arp(&set);

			for (int k = 0; ddhcpd_sum_ok && k < ddhcpd_sum.n_leased; k++)
				for (int i = 0; i < set.n; i++)
					if (!memcmp(set.c[i].mac, ddhcpd_sum.leased[k], 6))
						set.c[i].ipv4 = set.c[i].ddhcpd = true;
		}

		total = in_ddhcpd = 0;
		for (int i = 0; i < set.n; i++) {
			total += set.c[i].ipv4;
			in_ddhcpd += set.c[i].ddhcpd;
		}
		stamp = now;
		counted = true;
	}

	struct json_object *ret = json_object_new_object();
	json_object_object_add(ret, "total", json_object_new_int64(total));
	json_object_object_add(ret, "ddhcpd", json_object_new_int64(in_ddhcpd));
	return ret;
}


/* --- statistics: Ethernet ------------------------------------------------- */

/*
 * Aus /etc/board.json, einmal gelesen (aendert sich zur Laufzeit nicht):
 *  - die CPU-Ports der swconfig-Switches (switch.<name>.ports[].device),
 *  - die Ports, die das Board einer Rolle zuordnet (network.<rolle>.ports[]
 *    bzw. .device).
 */
#define MAX_CPU_PORTS 8
static char cpu_ports[MAX_CPU_PORTS][IFNAMSIZ];
static int n_cpu_ports = -1;

#define MAX_BOARD_PORTS 16
static char board_ports[MAX_BOARD_PORTS][IFNAMSIZ];
static int n_board_ports;

static void add_board_port(const char *name) {
	if (name && n_board_ports < MAX_BOARD_PORTS)
		snprintf(board_ports[n_board_ports++], IFNAMSIZ, "%s", name);
}

static void load_board(void) {
	if (n_cpu_ports >= 0)
		return;
	n_cpu_ports = 0;

	struct json_object *board = json_object_from_file("/etc/board.json");
	if (!board)
		return;

	struct json_object *network;
	if (json_object_object_get_ex(board, "network", &network) && json_object_is_type(network, json_type_object)) {
		json_object_object_foreach(network, role, net) {
			(void)role;
			struct json_object *v;
			if (json_object_object_get_ex(net, "device", &v))
				add_board_port(json_object_get_string(v));
			if (json_object_object_get_ex(net, "ports", &v) && json_object_is_type(v, json_type_array)) {
				size_t n = json_object_array_length(v);
				for (size_t i = 0; i < n; i++)
					add_board_port(json_object_get_string(json_object_array_get_idx(v, i)));
			}
		}
	}

	struct json_object *switches;
	if (json_object_object_get_ex(board, "switch", &switches) && json_object_is_type(switches, json_type_object)) {
		json_object_object_foreach(switches, name, sw) {
			(void)name;
			struct json_object *ports;
			if (!json_object_object_get_ex(sw, "ports", &ports) || !json_object_is_type(ports, json_type_array))
				continue;
			size_t n = json_object_array_length(ports);
			for (size_t i = 0; i < n && n_cpu_ports < MAX_CPU_PORTS; i++) {
				struct json_object *dev;
				if (json_object_object_get_ex(json_object_array_get_idx(ports, i), "device", &dev))
					snprintf(cpu_ports[n_cpu_ports++], IFNAMSIZ, "%s", json_object_get_string(dev));
			}
		}
	}
	json_object_put(board);
}

static bool is_cpu_port(const char *ifname) {
	for (int i = 0; i < n_cpu_ports; i++) {
		if (!strcmp(cpu_ports[i], ifname))
			return true;
	}
	return false;
}

static bool is_board_port(const char *ifname) {
	for (int i = 0; i < n_board_ports; i++) {
		if (!strcmp(board_ports[i], ifname))
			return true;
	}
	return false;
}

static bool admin_up(const char *ifname) {
	char path[64 + IFNAMSIZ], buf[32];
	snprintf(path, sizeof(path), "/sys/class/net/%s/flags", ifname);
	if (!read_line(path, buf, sizeof(buf)))
		return false;
	return strtoul(buf, NULL, 16) & IFF_UP;
}

/*
 * Ein Port, an den man ein Kabel steckt (auf fuenf Knoten geprueft, siehe
 * Firmware statuspage-ethlinks.patch):
 *  - hat einen device-Link (keine VLANs, Bridges, veth local-node/-port),
 *  - ist kein WLAN (phy80211/ bzw. wireless/),
 *  - ist kein DSA-Conduit (dsa/ gibt es nur dort),
 *  - ist kein swconfig-CPU-Port,
 *  - steht in board.json unter network oder ist administrativ oben. Das
 *    laesst eine unbenutzte GMAC ohne Buchse weg (eth1 auf der COVR-X1860),
 *    behaelt aber jeden Board-Port, auch ohne Rolle und ohne Link.
 */
static bool is_port(const char *ifname) {
	return netdev_has(ifname, "device") &&
		!netdev_has(ifname, "phy80211") && !netdev_has(ifname, "wireless") &&
		!netdev_has(ifname, "dsa") &&
		!is_cpu_port(ifname) &&
		(is_board_port(ifname) || admin_up(ifname));
}

/* Geschwindigkeit je Link-Modus, nur die Modi, die an Buchsen vorkommen. */
static const struct { int bit; int speed; } link_modes[] = {
	{ ETHTOOL_LINK_MODE_10baseT_Half_BIT, 10 },
	{ ETHTOOL_LINK_MODE_10baseT_Full_BIT, 10 },
	{ ETHTOOL_LINK_MODE_100baseT_Half_BIT, 100 },
	{ ETHTOOL_LINK_MODE_100baseT_Full_BIT, 100 },
	{ ETHTOOL_LINK_MODE_1000baseT_Half_BIT, 1000 },
	{ ETHTOOL_LINK_MODE_1000baseT_Full_BIT, 1000 },
	{ ETHTOOL_LINK_MODE_1000baseX_Full_BIT, 1000 },
	{ ETHTOOL_LINK_MODE_2500baseT_Full_BIT, 2500 },
	{ ETHTOOL_LINK_MODE_2500baseX_Full_BIT, 2500 },
	{ ETHTOOL_LINK_MODE_5000baseT_Full_BIT, 5000 },
	{ ETHTOOL_LINK_MODE_10000baseT_Full_BIT, 10000 },
};

/*
 * Hoechste Rate, die BEIDE Seiten angeboten haben (advertising und
 * lp_advertising aus ETHTOOL_GLINKSETTINGS). 0, wenn nicht ermittelbar.
 */
static int best_common_speed(int sock, const char *ifname) {
	struct {
		struct ethtool_link_settings req;
		__u32 masks[3 * 127];
	} ecmd;
	struct ifreq ifr;

	memset(&ecmd, 0, sizeof(ecmd));
	memset(&ifr, 0, sizeof(ifr));
	snprintf(ifr.ifr_name, IFNAMSIZ, "%s", ifname);
	ifr.ifr_data = (void *)&ecmd;

	/* Handshake: erst fragt man nach der Maskenlaenge, der Kernel antwortet
	 * mit ihrem Negativ, dann die eigentliche Abfrage. */
	ecmd.req.cmd = ETHTOOL_GLINKSETTINGS;
	if (ioctl(sock, SIOCETHTOOL, &ifr) || ecmd.req.link_mode_masks_nwords >= 0)
		return 0;
	int nwords = -ecmd.req.link_mode_masks_nwords;
	if (nwords > 127)
		return 0;
	ecmd.req.cmd = ETHTOOL_GLINKSETTINGS;
	ecmd.req.link_mode_masks_nwords = nwords;
	if (ioctl(sock, SIOCETHTOOL, &ifr) || ecmd.req.link_mode_masks_nwords != nwords)
		return 0;

	/* masks liegt direkt hinter req, also dort, wo link_mode_masks[] beginnt:
	 * supported, advertising, lp_advertising, je nwords Worte. */
	const __u32 *adv = &ecmd.masks[nwords];
	const __u32 *lp = &ecmd.masks[2 * nwords];
	int best = 0;
	for (size_t i = 0; i < sizeof(link_modes) / sizeof(link_modes[0]); i++) {
		int b = link_modes[i].bit;
		if (b / 32 >= nwords)
			continue;
		__u32 m = 1u << (b % 32);
		if ((adv[b / 32] & m) && (lp[b / 32] & m) && link_modes[i].speed > best)
			best = link_modes[i].speed;
	}
	return best;
}

/*
 * Die Aushandlung aendert sich nur mit dem Link. Gemerkt wird je Port die
 * Geschwindigkeit, bei der zuletzt gefragt wurde; das ioctl laeuft erst
 * wieder, wenn sie sich aendert (neu ausgehandelt, Kabel gewechselt).
 */
#define MAX_PORTS 16
static struct { char ifname[IFNAMSIZ]; int speed; int best; } port_cache[MAX_PORTS];

static int possible_cached(int sock, const char *ifname, int speed) {
	int free_slot = -1;
	for (int i = 0; i < MAX_PORTS; i++) {
		if (!port_cache[i].ifname[0]) {
			if (free_slot < 0)
				free_slot = i;
			continue;
		}
		if (strcmp(port_cache[i].ifname, ifname))
			continue;
		if (port_cache[i].speed != speed) {
			port_cache[i].speed = speed;
			port_cache[i].best = best_common_speed(sock, ifname);
		}
		return port_cache[i].best;
	}

	int best = best_common_speed(sock, ifname);
	if (free_slot >= 0) {
		snprintf(port_cache[free_slot].ifname, IFNAMSIZ, "%s", ifname);
		port_cache[free_slot].speed = speed;
		port_cache[free_slot].best = best;
	}
	return best;
}

static struct json_object * get_port(int sock, const char *ifname) {
	char path[128], buf[32];
	long long v;

	snprintf(path, sizeof(path), "/sys/class/net/%s/carrier", ifname);
	/* carrier ist bei einem abgeschalteten Interface nicht lesbar (EINVAL). */
	bool carrier = read_ll(path, &v) && v == 1;

	int speed = 0;
	const char *duplex = "";
	if (carrier) {
		snprintf(path, sizeof(path), "/sys/class/net/%s/speed", ifname);
		if (read_ll(path, &v) && v > 0)
			speed = v;
		snprintf(path, sizeof(path), "/sys/class/net/%s/duplex", ifname);
		if (read_line(path, buf, sizeof(buf))) {
			if (!strcmp(buf, "full"))
				duplex = "full";
			else if (!strcmp(buf, "half"))
				duplex = "half";
		}
	}

	/* Beide Seiten koennten mehr, der Link blieb darunter: der Fingerabdruck
	 * eines beschaedigten Kabels. Ein echtes 100-MBit-Geraet an einem
	 * Gigabit-Port bietet kein Gigabit an und ergibt 0. */
	int possible = 0;
	if (carrier && speed > 0 && sock >= 0) {
		int best = possible_cached(sock, ifname, speed);
		if (best > speed)
			possible = best;
	}

	struct json_object *ret = json_object_new_object();
	json_object_object_add(ret, "carrier", json_object_new_boolean(carrier));
	json_object_object_add(ret, "speed", json_object_new_int(speed));
	json_object_object_add(ret, "duplex", json_object_new_string(duplex));
	json_object_object_add(ret, "possible", json_object_new_int(possible));
	return ret;
}

static struct json_object * get_ethernet(void) {
	struct json_object *ret = json_object_new_object();

	load_board();

	DIR *d = opendir("/sys/class/net");
	if (!d)
		return ret;

	int sock = socket(AF_INET, SOCK_DGRAM | SOCK_CLOEXEC, 0);

	struct dirent *e;
	while ((e = readdir(d))) {
		char name[IFNAMSIZ];
		size_t len = strlen(e->d_name);
		if (e->d_name[0] == '.' || len >= IFNAMSIZ)
			continue;
		memcpy(name, e->d_name, len + 1);
		if (!is_port(name))
			continue;
		json_object_object_add(ret, name, get_port(sock, name));
	}

	if (sock >= 0)
		close(sock);
	closedir(d);
	return ret;
}


/* --- statistics: neanderfunk-domainhelper ---------------------------------- */

/*
 * Zustand von neanderfunk-domainhelper, nur was gerade laeuft; im Normalfall
 * fehlt der ganze Block. Die Zeiten in den Zustandsdateien sind Sekunden seit
 * dem Boot (/proc/uptime), gemeldet wird das Alter in Sekunden.
 *
 *   bridge       /tmp/neanderfunk-domainhelper.bridge/state
 *                "<zustand> <ziel> <seit> <domain> <nachbar> <geprueft> <grund>
 *                [<eigenes_vpn> <gegenseite_uplink>]" (1/0, ab domainhelper
 *                0.17), nur Zustand bridge (gesehen) oder cut (getrennt)
 *   follow       /tmp/neanderfunk-domainhelper.follow/state
 *                "<domain> <seit> <regel> [<wartezeit>]"
 *   island       /tmp/neanderfunk-domainhelper.island/since: ohne Gateway seit
 *   last_switch  /lib/gluon/core/sysconfig/neanderfunk_domainhelper_last_switch
 *                "<von> <nach> <wie> <unix-zeit> [<ueber>]", uebersteht den
 *                Neustart; <ueber> (Schnittstelle) ab domainhelper 0.17
 */

#define DH_FIELDS 10

static long long uptime_s(void) {
	char buf[64];
	if (!read_line("/proc/uptime", buf, sizeof(buf)))
		return -1;
	return strtoll(buf, NULL, 10);
}

static int split_fields(char *line, char **f, int max) {
	int n = 0;
	char *save = NULL;
	for (char *t = strtok_r(line, " \t", &save); t && n < max; t = strtok_r(NULL, " \t", &save))
		f[n++] = t;
	return n;
}

static bool parse_ll(const char *s, long long *val) {
	char *end;
	errno = 0;
	long long v = strtoll(s, &end, 10);
	if (errno || end == s || *end)
		return false;
	*val = v;
	return true;
}

static void add_age(struct json_object *obj, long long up, const char *since) {
	long long s;
	if (up >= 0 && parse_ll(since, &s) && s <= up)
		json_object_object_add(obj, "age", json_object_new_int64(up - s));
}

/* Wo die Bruecke haengt: Port (ebp:<bridge>:<port>), Bridge (eb:<bridge>),
 * Geraet (mif:<batman-if>:<wired-if>:<geraet>), sonst die Schnittstelle */
static const char * bridge_where(const char *t) {
	if (!strncmp(t, "ebp:", 4) || !strncmp(t, "mif:", 4)) {
		const char *p = strrchr(t, ':');
		return p ? p + 1 : t;
	}
	if (!strncmp(t, "eb:", 3) || !strncmp(t, "if:", 3))
		return t + 3;
	return t;
}

static struct json_object * get_domainhelper(void) {
	char line[256];
	char *f[DH_FIELDS];
	long long up = uptime_s();
	struct json_object *ret = json_object_new_object();
	bool any = false;

	if (read_line("/tmp/neanderfunk-domainhelper.bridge/state", line, sizeof(line))) {
		int n = split_fields(line, f, DH_FIELDS);
		if (n >= 5 && (!strcmp(f[0], "bridge") || !strcmp(f[0], "cut"))) {
			struct json_object *b = json_object_new_object();
			json_object_object_add(b, "state", json_object_new_string(f[0]));
			json_object_object_add(b, "where", json_object_new_string(bridge_where(f[1])));
			json_object_object_add(b, "domain", json_object_new_string(f[3]));
			json_object_object_add(b, "node", json_object_new_string(f[4]));
			if (n >= 7)
				json_object_object_add(b, "note", json_object_new_string(f[6]));
			if (n >= 9) {
				json_object_object_add(b, "own_vpn", json_object_new_boolean(!strcmp(f[7], "1")));
				json_object_object_add(b, "peer_uplink", json_object_new_boolean(!strcmp(f[8], "1")));
			}
			add_age(b, up, f[2]);
			json_object_object_add(ret, "bridge", b);
			any = true;
		}
	}

	if (read_line("/tmp/neanderfunk-domainhelper.follow/state", line, sizeof(line))) {
		int n = split_fields(line, f, DH_FIELDS);
		if (n >= 3) {
			struct json_object *o = json_object_new_object();
			long long w;
			json_object_object_add(o, "domain", json_object_new_string(f[0]));
			json_object_object_add(o, "rule", json_object_new_string(f[2]));
			add_age(o, up, f[1]);
			if (n >= 4 && parse_ll(f[3], &w))
				json_object_object_add(o, "wait", json_object_new_int64(w));
			json_object_object_add(ret, "follow", o);
			any = true;
		}
	}

	if (read_line("/tmp/neanderfunk-domainhelper.island/since", line, sizeof(line))) {
		struct json_object *o = json_object_new_object();
		add_age(o, up, line);
		json_object_object_add(ret, "island", o);
		any = true;
	}

	if (read_line("/lib/gluon/core/sysconfig/neanderfunk_domainhelper_last_switch", line, sizeof(line))) {
		int n = split_fields(line, f, DH_FIELDS);
		long long t;
		if (n >= 4 && parse_ll(f[3], &t)) {
			struct json_object *o = json_object_new_object();
			json_object_object_add(o, "from", json_object_new_string(f[0]));
			json_object_object_add(o, "to", json_object_new_string(f[1]));
			json_object_object_add(o, "how", json_object_new_string(f[2]));
			json_object_object_add(o, "time", json_object_new_int64(t));
			if (n >= 5)
				json_object_object_add(o, "via", json_object_new_string(f[4]));
			json_object_object_add(ret, "last_switch", o);
			any = true;
		}
	}

	if (!any) {
		json_object_put(ret);
		return NULL;
	}
	return ret;
}


/* --- Eingriffe der Checks --------------------------------------------------- */

/*
 * Was hotfix, linkcheck und wifi-blackout unternommen haben, aus den Dateien
 * von neanderfunk-common (event.sh). Die Antwort liest jeder: Es gehen nur
 * Check-Namen aus a-z, 0-9 und _, Stufen aus der festen Liste und Zahlen
 * hinaus. Alles andere faellt hier weg, egal was in den Dateien steht.
 */
#define IV_EVENTS "/tmp/neanderfunk.events"
#define IV_WIFI "/tmp/neanderfunk.wifi_restarts"
#define IV_REBOOTS "/lib/gluon/neanderfunk/reboots"
#define IV_MAX 10
#define IV_FIELDS 40

static bool iv_check_ok(const char *s) {
	size_t n = strspn(s, "abcdefghijklmnopqrstuvwxyz0123456789_");
	return n >= 1 && n <= 32 && !s[n];
}

static bool iv_stage_ok(const char *s) {
	static const char *const stages[] = {
		"reported", "wifi_restart", "tunneldigger", "wan", "port",
		"batman", "station", "reboot",
	};
	for (size_t i = 0; i < sizeof(stages) / sizeof(*stages); i++)
		if (!strcmp(s, stages[i]))
			return true;
	return false;
}

static bool iv_num(const char *s, long long *val) {
	return *s >= '0' && *s <= '9' && parse_ll(s, val);
}

/* Felder "<check>:<n>" als Objekt, NULL wenn keins gilt */
static struct json_object * iv_counts(char **f, int n) {
	struct json_object *ret = NULL;
	for (int i = 0; i < n; i++) {
		char *c = strchr(f[i], ':');
		long long v;
		if (!c)
			continue;
		*c = 0;
		if (!iv_check_ok(f[i]) || !iv_num(c + 1, &v) || v < 1)
			continue;
		if (!ret)
			ret = json_object_new_object();
		json_object_object_add(ret, f[i], json_object_new_int64(v));
	}
	return ret;
}

static struct json_object * iv_entry(const char *check, const char *stage, const char *uptime) {
	long long up;
	if (!iv_check_ok(check) || !iv_stage_ok(stage) || !iv_num(uptime, &up))
		return NULL;
	struct json_object *o = json_object_new_object();
	json_object_object_add(o, "check", json_object_new_string(check));
	json_object_object_add(o, "stage", json_object_new_string(stage));
	json_object_object_add(o, "uptime", json_object_new_int64(up));
	return o;
}

static struct json_object * get_interventions(void) {
	struct json_object *ret = json_object_new_object();
	struct json_object *last = json_object_new_array();
	struct json_object *o;
	char line[1024];
	char *f[IV_FIELDS];
	int n;

	if (read_line(IV_WIFI, line, sizeof(line))) {
		n = split_fields(line, f, IV_FIELDS);
		o = iv_counts(f, n);
		if (o)
			json_object_object_add(ret, "wifi_restarts", o);
	}

	/* "<check> <uptime> <check>:<n> ...", geschrieben kurz vor dem Reboot */
	if (read_line(IV_REBOOTS, line, sizeof(line))) {
		n = split_fields(line, f, IV_FIELDS);
		if (n > 2) {
			o = iv_counts(f + 2, n - 2);
			if (o)
				json_object_object_add(ret, "reboots", o);
			o = iv_entry(f[0], "reboot", f[1]);
			if (o) {
				json_object_object_add(o, "earlier_boot", json_object_new_boolean(true));
				json_object_array_add(last, o);
			}
		}
	}

	FILE *fp = fopen(IV_EVENTS, "r");
	if (fp) {
		for (int i = 0; i < IV_MAX && fgets(line, sizeof(line), fp); i++) {
			line[strcspn(line, "\r\n")] = 0;
			n = split_fields(line, f, IV_FIELDS);
			if (n != 3)
				continue;
			o = iv_entry(f[1], f[2], f[0]);
			if (o)
				json_object_array_add(last, o);
		}
		fclose(fp);
	}

	if (json_object_array_length(last))
		json_object_object_add(ret, "last", last);
	else
		json_object_put(last);
	return ret;
}


static struct json_object * respondd_provider_statistics(void) {
	struct json_object *nf = json_object_new_object();

	json_object_object_add(nf, "wireless", get_wireless());

	struct json_object *sc = get_ssid_changer();
	if (sc)
		json_object_object_add(nf, "ssid_changer", sc);

	json_object_object_add(nf, "ethernet", get_ethernet());
	json_object_object_add(nf, "system", get_system());

	struct json_object *temp = get_temperature();
	if (temp)
		json_object_object_add(nf, "temperature", temp);

	struct json_object *ddhcpd = get_ddhcpd();
	if (ddhcpd)
		json_object_object_add(nf, "ddhcpd", ddhcpd);

	json_object_object_add(nf, "clients_ipv4", get_clients_ipv4());

	struct json_object *dh = get_domainhelper();
	if (dh)
		json_object_object_add(nf, "domainhelper", dh);

	json_object_object_add(nf, "interventions", get_interventions());

	struct json_object *ret = json_object_new_object();
	json_object_object_add(ret, "neanderfunk", nf);
	return ret;
}


const struct respondd_provider_info respondd_providers[] = {
	{"nodeinfo", respondd_provider_nodeinfo},
	{"statistics", respondd_provider_statistics},
	{},
};
