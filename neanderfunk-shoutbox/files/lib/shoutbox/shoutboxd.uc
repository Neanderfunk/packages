// SPDX-License-Identifier: BSD-3-Clause
// shoutboxd: Funkdienst und Nachrichtenspeicher der Shoutbox.
//
// Haelt die Verbindung zum MeshCore-Companion am USB, nimmt Nachrichten per
// ubus an (shoutbox post) und legt die Listen als JSON in OUT ab. uhttpd
// liefert sie als Datei aus. Nichts davon geht ins Flash oder ins Log.
'use strict';

import * as fs from 'fs';
import * as uloop from 'uloop';
import * as ubus from 'ubus';
import * as digest from 'digest';
import { create as create_domain } from './domain.uc';

const env = getenv();
const OUT = env.SB_OUT || '/tmp/shoutbox';
const GAP_MIN = 10;
const GAP = max(GAP_MIN, +(env.SB_GAP || 60));   // Sekunden zwischen zwei Sendungen im selben Kanal, fuer alle zusammen
// "#kanal/scope/abstand", durch Leerzeichen getrennt. Jeder Kanal ist ein Bereich der Seite:
// mesh, mesh1, mesh2 ... Schluessel folgen aus den Namen, idx ist der Platz auf dem Modul.
function name_key(s) { return substr(hexdec(digest.sha256(s)), 0, 16); }
const CHANNELS = map(filter(split(env.SB_CHANNEL || '', ' '), length), (s, i) => {
	let p = split(s, '/');
	return { area: i ? `mesh${i}` : 'mesh', spec: s, name: p[0], scope: p[1] || '', gap: max(GAP_MIN, +(p[2] || GAP)),
		next: 0, secret: name_key(p[0]), idx: -1, on: true };
});
const SEND = env.SB_SEND != '0';
const KEEP = min(200, max(10, +(env.SB_KEEP || 50)));
const DEVICE = env.SB_DEVICE || '';
const USB = env.SB_USB != '0';                   // 0: USB-Anschluss nicht anfassen
const ADDR = env.SB_ADDR || '';
const ULA = env.SB_ULA || '';                   // leer: kein gemeinsamer Bereich der Domain
// Kurzname der Domain, z. B. 21_dias. So heisst der Bereich auf der Seite.
const DOMAIN = match(env.SB_DOMAIN || '', /^[A-Za-z0-9_-]{1,32}$/) ? '#' + env.SB_DOMAIN : '#domain';
const LAT = env.SB_LAT || '', LON = env.SB_LON || '';   // leer: kein freigegebener Standort
// Standorte des Routers, die nicht mehr freigegeben sind: stehen sie noch im Modul, kommen sie dort heraus
const HIDDEN = [ [ env.SB_HIDE_LAT || '', env.SB_HIDE_LON || '' ], [ env.SB_OLD_LAT || '', env.SB_OLD_LON || '' ] ];
const GRACE = +(env.SB_GRACE || 600);            // so lange bleibt die Seite ohne Board nutzbar
const NEED_MODULE = env.SB_NEED_MODULE != '0';   // 0: Seite auch ohne MeshCore-Modul, dann nur "Dieser Router" und Domainfunk
const NTP_FLAG = env.SB_NTP_FLAG || '/var/gluon/state/has_ntp_sync';

const QUEUE_MAX = 5;                             // je Kanal
const NAME_MIN = 2, NAME_MAX = 20;
const LOCAL_CHARS = 160;
const MESH_BYTES = 150;                          // wie die Quartierbox
const WIRE_BYTES = 160;                          // MAX_TEXT_LEN der MeshCore-Firmware, samt "Knotenname: "
const COOLDOWN = 3, WINDOW = 60, WINDOW_MAX = 5, DUP_SEC = 30;
const LOCAL_PER_MIN = 40;                        // alle Clients zusammen
const CLIENTS_MAX = 300;

const big_endian = ord(fs.readfile('/proc/self/exe', 6), 5) == 2;

function mono() { return clock(true)[0]; }
function now() { return fs.access(NTP_FLAG) ? time() : 0; }
function log(msg) { warn(`shoutbox: ${msg}\n`); }

// --- Text -----------------------------------------------------------------

// Nur gueltiges UTF-8, Steuerzeichen und Schreibrichtungs-Tricks weg,
// Leerraum zusammengefasst.
function clean(s) {
	if (type(s) != 'string') return '';
	let out = '', n = length(s);
	for (let i = 0; i < n; ) {
		let c = ord(s, i), l = c < 0x80 ? 1 : c >= 0xc2 && c < 0xe0 ? 2 : c >= 0xe0 && c < 0xf0 ? 3 : c >= 0xf0 && c < 0xf5 ? 4 : 0;
		if (!l || i + l > n) { i++; continue; }
		if (l == 1) { out += (c < 0x20 || c == 0x7f) ? ' ' : chr(c); i++; continue; }
		let cp = c & (0xff >> (l + 1)), ok = true;
		for (let k = 1; k < l; k++) {
			let d = ord(s, i + k);
			if ((d & 0xc0) != 0x80) { ok = false; break; }
			cp = (cp << 6) | (d & 0x3f);
		}
		if (!ok) { i++; continue; }
		let bad = (l == 3 && cp < 0x800) || (l == 4 && (cp < 0x10000 || cp > 0x10ffff)) || (cp >= 0xd800 && cp < 0xe000)
			|| (cp >= 0x80 && cp < 0xa0) || cp == 0xad || cp == 0x61c || cp == 0x180e || (cp >= 0xe0000 && cp <= 0xe0fff) || cp == 0x200b || cp == 0x200e || cp == 0x200f || cp == 0x2028 || cp == 0x2029
			|| (cp >= 0x202a && cp <= 0x202e) || (cp >= 0x2060 && cp <= 0x2069) || cp == 0xfeff;
		if (!bad) out += substr(s, i, l);
		i += l;
	}
	return trim(replace(out, / +/g, ' '));
}

function chars(s) {
	let n = 0;
	for (let i = 0; i < length(s); i++) if ((ord(s, i) & 0xc0) != 0x80) n++;
	return n;
}

// Name eines fremden Routers. Mit @ saehe er aus wie unsere Kennzeichnung "@lokal".
function label(s) {
	let out = trim(replace(clean(s), /@/g, ''));
	return chars(out) <= 63 ? out : '?';
}
const HOST = label(env.SB_HOST) || 'Router';     // Name dieses Routers im Bereich der Domain

// --- Zustand und Ablage ---------------------------------------------------

let areas = {
	local: { file: 'local.json', rev: 0, list: [] },
};
for (let c in CHANNELS) areas[c.area] = { file: `${c.area}.json`, rev: 0, list: [], chan: c };
let radio = { state: 'search', node: '', last_seen: 0 };
let queue = [], hold;
let domain = null;                               // Bereich aller Shoutboxen dieser Freifunk-Domain
let next_id = 1, air_free = 0, active = false, module_here = false, state_json = '';
let write_failed = false;
// Unterscheidet zwei Laeufe: Nach einem Neustart fangen die Nummern von vorn an.
const RUN = substr(hexenc(fs.open('/dev/urandom').read(4)), 0, 8);

function put_file(name, data) {
	let tmp = `${OUT}/.${name}`;
	let ok = fs.writefile(tmp, data) == length(data) && fs.rename(tmp, `${OUT}/${name}`);
	if (!ok && !write_failed) log(`${OUT}/${name} nicht schreibbar: ${fs.error()}`);
	write_failed = !ok;
}

function mesh_bytes() {
	return min(MESH_BYTES, WIRE_BYTES - length(radio.node) - 2);
}

function save_state() {
	let revs = {};
	for (let k, a in areas) revs[k] = a.rev;
	let s = sprintf('%J', {
		run: RUN, active, radio: radio.state, node: radio.node, send: SEND,
		channels: map(filter(CHANNELS, c => c.on && (NEED_MODULE || module_here)), c => ({ area: c.area, name: c.name, gap: c.gap })),
		domain: domain ? DOMAIN : '', peers: domain ? domain.count() : 0,
		bytes: mesh_bytes(), chars: LOCAL_CHARS, queue: length(queue), queue_max: QUEUE_MAX, revs,
	});
	if (s == state_json) return;
	state_json = s;
	put_file('state.json', s);
}

function save(area) {
	let a = areas[area];
	a.rev++;
	put_file(a.file, sprintf('%J', { run: RUN, rev: a.rev, list: a.list }));
	save_state();
}

function add(area, m) {
	let a = areas[area];
	m.id = next_id++;
	push(a.list, m);
	while (length(a.list) > KEEP) shift(a.list);
	return m;
}

// Modul da oder laenger als GRACE weg
function set_module(here) {
	if (here == module_here) return;
	module_here = here;
	if (!here) {
		if (!NEED_MODULE) radio.node = '';
		let old = queue;
		queue = [];
		for (let q in old) q.m.state = 'failed';
		for (let q in old) save(q.chan.area);
	}
	save_state();
}

function set_active(on) {
	if (on == active) return;
	active = on;
	// Marke fuer den Menueeintrag der Statusseite
	if (on) put_file('active', ADDR + '\n');
	else fs.unlink(`${OUT}/active`);
	domain?.enable(on);
	log(on ? 'Shoutbox an' : 'kein Board, Shoutbox aus');
	save_state();
}

function set_radio(state) {
	if (radio.state == state) return;
	radio.state = state;
	save_state();
}

// --- Annahme --------------------------------------------------------------

let clients = {}, local_times = [];

function prune() {
	let t = mono();
	local_times = filter(local_times, x => t - x < 60);
	for (let k, c in clients)
		if (t - c.last >= max(WINDOW, DUP_SEC)) delete clients[k];
}

function waiting(chan) { return filter(queue, q => q.chan == chan); }

// Sekunden, bis im Kanal die Nachricht nach den ersten n wartenden an der Reihe ist.
// Was gerade in anderen Kanaelen wartet, kann es etwas verlaengern.
function wait_for_tx(chan, n) {
	let t = max(0, chan.next - mono(), air_free - mono());
	for (let q in slice(waiting(chan), 0, n)) t += max(chan.gap, hold(q.wire));
	return t;
}

function post(a) {
	let t = mono();
	if (!active) return { e: 'off' };
	let chan = areas[a.area]?.chan, near = a.area == 'local' || (domain && a.area == 'domain');
	if (!near && !chan?.on) return { e: 'bad' };
	let name = clean(a.name), text = clean(a.text), who = a.client || '?';
	// Der Doppelpunkt trennt im Funkkanal Name und Text.
	name = trim(replace(name, /[:@]/g, ''));
	if (chars(name) < NAME_MIN || chars(name) > NAME_MAX) return { e: 'name' };
	if (!length(text)) return { e: 'empty' };

	prune();
	let c = clients[who];
	if (!c) {
		if (length(clients) >= CLIENTS_MAX) return { e: 'busy', wait: 30 };
		c = clients[who] = { last: -1000, times: [], text: '' };
	}
	if (t - c.last < COOLDOWN) return { e: 'wait', wait: COOLDOWN - (t - c.last) };
	c.times = filter(c.times, x => t - x < WINDOW);
	if (length(c.times) >= WINDOW_MAX) return { e: 'wait', wait: max(1, WINDOW - (t - c.times[0])) };
	if (c.text == a.area + text && t - c.last < DUP_SEC) return { e: 'dup', wait: DUP_SEC - (t - c.last) };

	let res = { ok: true };
	if (near) {
		if (chars(text) > LOCAL_CHARS) return { e: 'long' };
		if (length(local_times) >= LOCAL_PER_MIN) return { e: 'busy', wait: 10 };
		push(local_times, t);
		if (a.area == 'domain') {
			res.id = next_id++;
			domain.post({ id: res.id, node: HOST, name, text, ts: now(), own: true });
		}
		else {
			res.id = add('local', { name, text, ts: now() }).id;
			save('local');
		}
	}
	else {
		if (!SEND) return { e: 'readonly' };
		if (radio.state != 'ok') return { e: 'radio' };
		let wire = `${name}: ${text}`;
		if (length(wire) > mesh_bytes()) return { e: 'long' };
		let before = waiting(chan), mine = filter(queue, q => q.who == who)[0];
		if (mine) return { e: 'queued', wait: wait_for_tx(mine.chan, index(waiting(mine.chan), mine)) || 1 };
		if (length(before) >= QUEUE_MAX) return { e: 'full', wait: wait_for_tx(chan, 0) || 1 };
		res.wait = wait_for_tx(chan, length(before));
		let m = add(chan.area, { node: radio.node, name, text, ts: now(), own: true, state: 'queued' });
		push(queue, { m, wire, who, chan, tries: 0 });
		res.id = m.id;
		save(chan.area);
	}
	c.last = t; c.text = a.area + text; push(c.times, t);
	return res;
}

// --- Companion-Protokoll --------------------------------------------------

const CMD_SET_NAME = 8, CMD_SET_RADIO = 11, CMD_SET_TX = 12, CMD_SET_TUNING = 21, CMD_SET_HASHMODE = 61, CMD_SET_REGION = 63;
const CMD_APP_START = 1, CMD_SEND_CHAN = 3, CMD_GET_TIME = 5, CMD_SET_TIME = 6, CMD_SYNC = 10, CMD_SET_LATLON = 14,
	CMD_QUERY = 22, CMD_GET_CHAN = 31, CMD_SET_CHAN = 32, CMD_SCOPE = 54,
	CMD_CONTACTS = 4, CMD_STORAGE = 20, CMD_TUNING = 43, CMD_STATS = 56, CMD_AUTOADD = 59, CMD_REGION = 64, CMD_CLI = 66;
const R_OK = 0, R_ERR = 1, R_CONTACT = 7, R_CHAN = 8, R_TIME = 9, R_NOMORE = 10, R_INFO = 13, R_SELF = 5,
	R_CONTACT3 = 16, R_CHAN3 = 17, R_CHANINFO = 18, R_CHANDATA = 27, PUSH_WAITING = 0x83,
	R_CONTACTS = 2, R_STORAGE = 12, R_TUNING = 23, R_STATS = 24, R_AUTOADD = 25, R_REGION = 28, R_CLI = 29, PUSH_RX = 0x88;
const FRAME_MAX = 300;

let dev = null;      // { path, fh, watch, buf }
let job = null;      // laufender Befehl { expect, cb, timer }
let jobs = [];
let syncing = false, misses = 0, bad_until = {}, strange = {}, was_reset = {};

function le32(n) { return chr(n & 255, (n >> 8) & 255, (n >> 16) & 255, (n >> 24) & 255); }
function rd32(s, i) { return ord(s, i) | (ord(s, i + 1) << 8) | (ord(s, i + 2) << 16) | (ord(s, i + 3) << 24); }
function host32(n) {
	return big_endian ? chr((n >> 24) & 255, (n >> 16) & 255, (n >> 8) & 255, n & 255) : le32(n);
}
function cstr(s) {
	let i = index(s, '\0');
	return i < 0 ? s : substr(s, 0, i);
}

let drop, connect, sync, pump;

// --- Statusseite ----------------------------------------------------------

// Nichts Geheimes: keine PIN, keine Namen aus dem Adressbuch, keine fremden Kanaele.
let info = {}, live = {}, connected = 0, no_stats = false;
// Der Kanal "Public" hat auf allen Modulen denselben, veroeffentlichten Schluessel.
const PUBLIC_KEY = hexdec('8b3387e9c5cdea6ac9e5edbaa115cd72');
let public_idx = -1;
let heard = {}, names = {};                      // gehoerte Repeater, Namen aus ihren Adverts
const HEARD_MAX = 60, HEARD_SEC = 6 * 3600, NAMES_MAX = 300;

function signed32(n) { return n >= 0x80000000 ? n - 0x100000000 : n; }
function rd16(s, i) { return ord(s, i) | (ord(s, i + 1) << 8); }
function s8(n) { return n > 127 ? n - 256 : n; }
function s16(n) { return n > 32767 ? n - 65536 : n; }

// Statistik fuer Nerds: 24 Stundenfaecher im RAM. Von Leuten wird nur die
// Anzahl ausgegeben, gemerkt sind dafuer gekuerzte Schluessel und Pruefsummen.
// Eintraege je Stunde und Liste. Unter 256 MB RAM weniger: voll sind das auf dem
// EX400 rund 2 statt 5 MB. Geraete mit 256 MB melden oft nur gut 180 MB.
const SET_MAX = +(match(fs.readfile('/proc/meminfo') || '', /MemTotal: *([0-9]+)/)?.[1] || 0) < 150000 ? 200 : 1000;
let hours = [], last_rx = 0, fun = {}, fun_start = mono();

function hour() {
	let h = int(mono() / 3600), b = hours[length(hours) - 1];
	if (!b || b.h != h) {
		b = { h, ts: now(), rx: 0, hops: 0, flood: 0, far: 0, quiet: 0, msgs: 0, own: 0, ping: 0, pong: 0, test: 0, dm: 0, open: 0, other: 0,
			packets: {}, users: {}, writers: {}, channels: {}, repeaters: {} };
		push(hours, b);
	}
	while (hours[0].h <= h - 24) shift(hours);
	return b;
}

function mark(set, key) {
	if (set[key] || length(set) < SET_MAX) set[key] = (set[key] || 0) + 1;
}

function short_key(s) { return substr(digest.sha256(s), 0, 8); }

function count_message(m) {
	let b = hour(), t = lc(m.text);
	b.msgs++;
	if (m.own) b.own++;
	mark(b.writers, short_key(m.own ? `@${m.name}` : `${m.node}/${m.name}`));
	for (let w in [ 'ping', 'pong', 'test' ])
		if (match(t, regexp(`(^|[^a-z])${w}([^a-z]|$)`))) b[w]++;
}

function sum_up() {
	hour();
	let f = { since: min(24 * 3600, mono() - fun_start), rx: 0, msgs: 0, own: 0, ping: 0, pong: 0, test: 0, dm: 0, open: 0, other: 0, far: 0, quiet: 0, bars: [] };
	let hops = 0, flood = 0, most = 0, top = null, sets = { packets: {}, users: {}, writers: {}, channels: {}, repeaters: {} };
	for (let b in hours) {
		for (let k in [ 'rx', 'msgs', 'own', 'ping', 'pong', 'test', 'dm', 'open', 'other' ]) f[k] += b[k];
		hops += b.hops; flood += b.flood;
		f.far = max(f.far, b.far); f.quiet = max(f.quiet, b.quiet);
		if (b.rx && (!top || b.rx > top.rx)) top = b;
		for (let k, set in sets) for (let x, n in b[k]) set[x] = (set[x] || 0) + n;
	}
	for (let k, n in sets.packets) most = max(most, n);
	for (let k, set in sets) f[k] = length(set);
	f.echo = most;
	f.hops = flood ? hops * 1.0 / flood : 0;
	f.quiet = max(f.quiet, last_rx ? mono() - last_rx : 0);
	f.top = top ? { ts: top.ts, rx: top.rx } : null;
	let h = int(mono() / 3600);
	for (let i = 23; i >= 0; i--) push(f.bars, filter(hours, b => b.h == h - i)[0]?.rx || 0);
	fun = f;
}

function save_status() {
	let t = mono(), list = [];
	for (let id, h in heard) push(list, { id, name: names[id]?.name || '', lat: names[id]?.lat, lon: names[id]?.lon, snr: h.snr, rssi: h.rssi, ago: t - h.last, n: h.n });
	list = slice(sort(list, (a, b) => a.ago - b.ago), 0, 25);
	put_file('status.json', sprintf('%J', {
		time: now(), radio: radio.state, node: radio.node, device: dev?.path || '',
		connected: connected ? t - connected : 0, clock: dev ? t + dev.clock : 0,
		channels: map(filter(CHANNELS, c => c.idx >= 0), c => ({ name: c.name, idx: c.idx, scope: c.scope, gap: c.gap })),
		domain_name: DOMAIN,
		domain: domain ? sort(domain.peers(), (a, b) => a.ago - b.ago) : null,
		send: SEND, queue: length(queue), info, live, heard: list, fun,
	}));
}

// Ein empfangenes Paket. Bei Flood steht hinten im Pfad, wer es zuletzt
// weitergegeben hat, also wen das Modul wirklich gehoert hat.
function heard_packet(f) {
	let p = substr(f, 3), head = ord(p, 0), route = head & 3, i = route ? 1 : 5;
	if (route == 3) i = 5;
	if (length(p) < i + 2) return;
	let pl = ord(p, i++), size = (pl >> 6) + 1, hops = pl & 63, id = '', t = mono();
	if (size > 3 || length(p) <= i + hops * size) return;
	let path = substr(p, i, hops * size), type = (head >> 2) & 15, b = hour();
	i += hops * size;
	b.rx++;
	b.quiet = max(b.quiet, last_rx ? t - last_rx : 0);
	last_rx = t;
	mark(b.packets, short_key(type + substr(p, i)));
	if (type == 5 || type == 6) mark(b.channels, ord(p, i));
	// Direkt gerichtete Pakete nennen den Weg vor sich, nicht den hinter sich.
	if (route > 1) return;
	b.flood++;
	b.hops += hops;
	b.far = max(b.far, hops);
	// Auf 1 Byte gekuerzt, weil Absender die Laenge selbst waehlen: eher zu wenig als doppelt gezaehlt.
	for (let k = 0; k < hops; k++) mark(b.repeaters, ord(path, k * size));
	if (hops) id = hexenc(substr(path, (hops - 1) * size, size));
	// Advert: Schluessel 32, Zeit 4, Signatur 64, dann Art und Name. Nur Repeater
	// und Raum-Server, die Geraete einzelner Leute gehoeren nicht auf die Seite.
	if (type == 4 && length(p) > i + 100) {
		let kind = ord(p, i + 100), o = i + 101 + (kind & 0x10 ? 8 : 0) + (kind & 0x20 ? 2 : 0) + (kind & 0x40 ? 2 : 0);
		if ((kind & 15) == 1) mark(b.users, hexenc(substr(p, i, 4)));
		if ((kind & 15) == 2 || (kind & 15) == 3) {
			let key = hexenc(substr(p, i, 4));
			if (names[key] || length(names) < NAMES_MAX)
				names[key] = {
					name: kind & 0x80 ? substr(clean(cstr(substr(p, o))), 0, 32) : '',
					lat: kind & 0x10 && length(p) >= i + 109 ? signed32(rd32(p, i + 101)) / 1000000.0 : null,
					lon: kind & 0x10 && length(p) >= i + 109 ? signed32(rd32(p, i + 105)) / 1000000.0 : null,
				};
			if (!hops) id = key;
		}
	}
	if (!id) return;
	// Pfade nennen nur die ersten 1 bis 3 Byte des Schluessels: bei genau einem Treffer zuordnen.
	if (length(id) < 8) {
		let hit = filter(keys(names), k => index(k, id) == 0);
		// Derselbe Repeater, einmal kuerzer und einmal laenger genannt: unter dem laengeren fuehren.
		if (!length(hit)) hit = filter(keys(heard), k => index(k, id) == 0);
		if (length(hit) == 1) id = hit[0];
	}
	for (let k in keys(heard))
		if (k != id && index(id, k) == 0) { heard[id] = heard[id] || heard[k]; delete heard[k]; }
	heard[id] = { snr: s8(ord(f, 1)) / 4.0, rssi: s8(ord(f, 2)), last: t, n: (heard[id]?.n || 0) + 1 };
	if (length(heard) > HEARD_MAX) {
		let old = null;
		for (let k, h in heard) if (old == null || h.last < heard[old].last) old = k;
		delete heard[old];
	}
}

function next_job() {
	if (job || !dev || !length(jobs)) return;
	job = shift(jobs);
	let me = job;
	let f = job.frame;
	if (dev.fh.write('<' + chr(length(f) & 255, length(f) >> 8) + f) == null || !dev.fh.flush())
		return drop('Schreiben fehlgeschlagen');
	job.timer = uloop.timer(4000, () => {
		if (job != me) return;
		job = null;
		me.cb(null);
		if (radio.state == 'ok' && ++misses >= 3) return drop('antwortet nicht mehr');
		next_job();
	});
}

function cmd(frame, expect, cb) {
	push(jobs, { frame, expect, cb });
	next_job();
}

function radio_message(f) {
	let v3 = ord(f, 0) == R_CHAN3, o = v3 ? 4 : 1;
	if (length(f) < o + 7 || ord(f, o + 2) != 0) return;
	let chan = filter(CHANNELS, c => c.on && c.idx == ord(f, o))[0];
	// Kanal liegt auf dem Modul, gehoert aber nicht zur Shoutbox: nur zaehlen, "Public" fuer sich
	if (!chan) { hour()[ord(f, o) == public_idx ? 'open' : 'other']++; return; }
	let hops = ord(f, o + 1), raw = clean(cstr(substr(f, o + 7)));
	if (!length(raw)) return;
	let m = { node: '', name: '', text: raw, ts: now() };
	// "Knotenname: Text", von einer Box "Knotenname: Handle: Text"
	let i = index(raw, ': ');
	if (i > 0 && i <= 32) {
		// Mit @ saehe ein fremder Name aus wie unsere eigene Kennzeichnung "@lokal".
		m.node = trim(replace(substr(raw, 0, i), /@/g, ''));
		m.text = substr(raw, i + 2);
		let k = index(m.text, ': ');
		if (k > 0 && chars(substr(m.text, 0, k)) <= NAME_MAX && k + 2 < length(m.text)) {
			m.name = trim(replace(substr(m.text, 0, k), /@/g, ''));
			m.text = substr(m.text, k + 2);
		}
	}
	if (hops != 255) m.hops = hops & 63;
	if (v3) { let q = ord(f, 1); m.snr = (q > 127 ? q - 256 : q) / 4.0; }
	add(chan.area, m);
	count_message(m);
	save(chan.area);
}

function on_frame(f) {
	let code = ord(f, 0);
	if (code == PUSH_WAITING) { sync(); return; }
	if (code == PUSH_RX && length(f) > 5) { heard_packet(f); return; }
	if (code >= 0x80 || !job || index(job.expect, code) < 0) return;
	let j = job;
	job = null;
	misses = 0;
	j.timer.cancel();
	j.cb(f);
	next_job();
}

function on_data(data) {
	dev.buf += data;
	while (dev) {
		let i = index(dev.buf, '>');
		if (i < 0) { dev.buf = ''; return; }
		if (i > 0) dev.buf = substr(dev.buf, i);
		if (length(dev.buf) < 3) return;
		let l = ord(dev.buf, 1) | (ord(dev.buf, 2) << 8);
		// Beim Start des Boards kommt Text, in dem auch ein ">" stehen kann.
		if (!l || l > FRAME_MAX) { dev.buf = substr(dev.buf, 1); continue; }
		if (length(dev.buf) < 3 + l) return;
		let f = substr(dev.buf, 3, l);
		dev.buf = substr(dev.buf, 3 + l);
		on_frame(f);
	}
}

// Der Watcher haengt am offenen Geraet. Gelesen wird ueber ein zweites, kurz
// geoeffnetes: ucode puffert, und ein einmal gemeldetes Dateiende bliebe sonst
// haengen. Mit VMIN=0 kommt genau das zurueck, was gerade da ist.
function on_readable() {
	if (!dev) return;
	let fh = fs.open(dev.path, 'r');
	let data = fh ? fh.read(4096) : null;
	if (fh) fh.close();
	if (length(data)) { dev.idle = 0; on_data(data); }
	else if (!fh || ++dev.idle > 5) drop('Verbindung weg');
}

// baud 0 legt auf: Der Kernel nimmt DTR weg, RTS bleibt. Das ist bei Modulen mit
// ESP32-S3 am eigenen USB-Anschluss die Reset-Stellung.
function set_raw(fh, baud) {
	// TCGETS2/TCSETS2: die einzigen termios-Aufrufe, deren Nummer ucode auf
	// allen Architekturen richtig bildet. 44 Byte, auf MIPS 48.
	for (let size in [ 44, 48 ]) {
		let t = fh.ioctl(fs.IOC_DIR_READ, 0x54, 0x2a, size);
		if (!t) continue;
		let cc = substr(t, 17, size - 25), vmin = size == 48 ? 4 : 6, vtime = 5;
		let c2 = '';
		for (let i = 0; i < length(cc); i++) c2 += (i == vmin || i == vtime) ? '\0' : substr(cc, i, 1);
		// c_cflag: CS8 | CREAD | CLOCAL | BOTHER, alles andere aus
		let n = host32(0) + host32(0) + host32(baud ? 0x18b0 : 0x08b0) + host32(0) + '\0' + c2 + host32(baud) + host32(baud);
		return length(n) == size && fh.ioctl(fs.IOC_DIR_WRITE, 0x54, 0x2b, n) != null;
	}
	return false;
}

drop = function(why) {
	if (!dev) return;
	log(`${dev.path}: ${why}`);
	bad_until[dev.path] = mono() + 5;
	if (dev.watch) dev.watch.delete();
	dev.fh.close();
	dev = null;
	if (job?.timer) job.timer.cancel();
	job = null;
	jobs = [];
	syncing = false;
	misses = 0;
	for (let c in CHANNELS) c.idx = -1;
	connected = 0;
	live = {};
	// Unklar, ob die laufende Nachricht noch hinausging: zaehlt als Versuch.
	for (let q in queue) if (q.busy) { q.busy = false; q.tries++; }
	set_radio('lost');
	save_status();
};

function not_ours(why) {
	let p = dev?.path;
	drop(why);
	if (!p) return;
	// Kein MeshCore-Modul, etwa ein Adapter fuer etwas anderes: immer seltener fragen,
	// nach 1, 10 und 60 Minuten. Abziehen und Einstecken faengt von vorn an.
	strange[p] = (strange[p] || 0) + 1;
	bad_until[p] = mono() + (strange[p] > 2 ? 3600 : strange[p] > 1 ? 600 : 60);
}

// Nach einem Neustart des Routers antwortet das Modul manchmal nicht mehr, obwohl
// es laeuft. Ein Neustart ueber die Steuerleitung hilft. Einmal je Ausfall, damit
// ein fremdes Geraet am USB-Anschluss nicht dauernd neu gestartet wird.
function reset_module() {
	let d = dev;
	was_reset[d.path] = true;
	log(`${d.path}: keine Antwort, Modul wird neu gestartet`);
	set_raw(d.fh, 0);
	uloop.timer(1000, () => {
		if (dev != d) return;
		set_raw(d.fh, 115200);
		drop('Neustart des Moduls ausgeloest');
		bad_until[d.path] = mono() + 6;
	});
}

sync = function() {
	if (syncing || !dev || radio.state != 'ok') return;
	syncing = true;
	let step;
	step = function() {
		cmd(chr(CMD_SYNC), [ R_NOMORE, R_CHAN, R_CHAN3, R_CONTACT, R_CONTACT3, R_CHANDATA ], f => {
			if (!f) { syncing = false; return; }
			let code = ord(f, 0);
			if (code == R_NOMORE) { syncing = false; return; }
			// Direktnachrichten an das Board gehen niemanden etwas an und werden verworfen, nur gezaehlt.
			if (code == R_CONTACT || code == R_CONTACT3) hour().dm++;
			if (code == R_CHAN || code == R_CHAN3) radio_message(f);
			step();
		});
	};
	step();
};

// Was sich selten aendert: beim Verbinden und dann alle 10 Minuten
function refresh_info() {
	const ask = (frame, code, len, cb) => cmd(frame, [ code, R_ERR ], f => {
		if (f && ord(f, 0) == code && length(f) >= len) cb(f);
	});
	ask(chr(CMD_REGION), R_REGION, 1, f => { info.region = clean(cstr(substr(f, 1, 31))); });
	ask(chr(CMD_TUNING), R_TUNING, 9, f => { info.rx_delay = rd32(f, 1) / 1000.0; info.airtime = rd32(f, 5) / 1000.0; });
	ask(chr(CMD_AUTOADD), R_AUTOADD, 2, f => { info.autoadd = ord(f, 1); });
	ask(chr(CMD_STORAGE), R_STORAGE, 11, f => { info.used_kb = rd32(f, 3); info.total_kb = rd32(f, 7); });
	// Manche Module haben einen eigenen Empfangsverstaerker. Er hebt RSSI und Rauschen an.
	if (info.proto >= 14) ask(chr(CMD_CLI) + 'get radio.fem.rxgain', R_CLI, 2, f => {
		let on = match(substr(f, 1), /> (on|off)/);
		if (on) info.rx_amp = on[1] == 'on';
	});
	// "Seit" in ferner Zukunft: Es kommt nur die Anzahl, nicht das ganze Adressbuch.
	ask(chr(CMD_CONTACTS) + le32(0xffffffff), R_CONTACTS, 5, f => { info.contacts = rd32(f, 1); });
}

function refresh_live() {
	if (no_stats || radio.state != 'ok') return save_status();
	const ask = (type, len, cb) => cmd(chr(CMD_STATS, type), [ R_STATS, R_ERR ], f => {
		if (f && ord(f, 0) == R_STATS && ord(f, 1) == type && length(f) >= len) cb(f);
		else if (f) no_stats = true;             // Firmware vor Protokoll 8
		if (type == 2) save_status();
	});
	ask(0, 11, f => { live.battery = rd16(f, 2); live.uptime = rd32(f, 4); live.errors = rd16(f, 8); live.queue = ord(f, 10); });
	ask(1, 14, f => {
		live.noise = s16(rd16(f, 2)); live.rssi = s8(ord(f, 4)); live.snr = s8(ord(f, 5)) / 4.0;
		live.tx_air = rd32(f, 6); live.rx_air = rd32(f, 10);
	});
	ask(2, 30, f => {
		live.recv = rd32(f, 2); live.sent = rd32(f, 6); live.sent_flood = rd32(f, 10); live.sent_direct = rd32(f, 14);
		live.recv_flood = rd32(f, 18); live.recv_direct = rd32(f, 22); live.recv_errors = rd32(f, 26);
	});
}

function ready() {
	radio.last_seen = mono();
	was_reset = {};
	for (let c in CHANNELS) c.on = c.idx >= 0;
	log(`Board "${radio.node}" bereit: ` + join(', ', map(filter(CHANNELS, c => c.on),
		c => `${c.name} auf Platz ${c.idx}${c.scope ? ', Scope ' + c.scope : ''}`)));
	set_radio('ok');
	save_state();
	set_module(true);
	set_active(true);
	connected = mono();
	sync();
	refresh_info();
	sum_up();
	refresh_live();
}

// Alle eingestellten Kanaele auf dem Modul suchen und fehlende auf freie Plaetze
// setzen. Ohne den ersten laeuft nichts, ein weiterer fehlt dann nur auf der Seite.
function setup_channels(count) {
	let zero = '', free = [], used = 0, look, fill;
	for (let i = 0; i < 16; i++) zero += '\0';
	public_idx = -1;
	look = function(i) {
		if (i >= count) {
			info.channels_other = used - length(filter(CHANNELS, c => c.idx >= 0));
			return fill(0);
		}
		cmd(chr(CMD_GET_CHAN, i), [ R_CHANINFO, R_ERR ], f => {
			if (!f) return drop('keine Antwort auf die Kanalabfrage');
			if (ord(f, 0) == R_CHANINFO && length(f) >= 50) {
				let key = substr(f, 34, 16);
				for (let c in CHANNELS) if (c.secret == key && c.idx < 0) c.idx = i;
				if (key == PUBLIC_KEY && public_idx < 0) public_idx = i;
				// Platz 0 ist ueblicherweise "Public", belegte Plaetze bleiben, wie sie sind.
				if (key != zero) used++;
				else if (i > 0 && cstr(substr(f, 2, 32)) == '') push(free, i);
			}
			look(i + 1);
		});
	};
	fill = function(k) {
		if (k >= length(CHANNELS)) return ready();
		let c = CHANNELS[k];
		if (c.idx >= 0) return fill(k + 1);
		let slot = shift(free), name = substr(c.name, 0, 31);
		if (slot == null) {
			if (!k) return not_ours('kein freier Kanalplatz auf dem Board');
			log(`kein freier Kanalplatz fuer ${c.name}`);
			return fill(k + 1);
		}
		while (length(name) < 32) name += '\0';
		cmd(chr(CMD_SET_CHAN, slot) + name + c.secret, [ R_OK, R_ERR ], f => {
			if (f && ord(f, 0) == R_OK) {
				c.idx = slot;
				log(`Kanal ${c.name} auf Platz ${slot} angelegt`);
			}
			else if (!k) return not_ours('Kanal liess sich nicht setzen');
			else log(`Kanal ${c.name} liess sich nicht setzen`);
			fill(k + 1);
		});
	};
	look(0);
}

function sync_time(cb) {
	cmd(chr(CMD_GET_TIME), [ R_TIME, R_ERR ], f => {
		let t = f && ord(f, 0) == R_TIME && length(f) >= 5 ? rd32(f, 1) : 0, n = now();
		dev && (dev.clock = t - mono());
		// Nur mit gestellter Router-Uhr. Das Board nimmt ohnehin nur spaetere Zeiten an.
		if (!n || n - t < 3) return cb && cb();
		cmd(chr(CMD_SET_TIME) + le32(n), [ R_OK, R_ERR ], r => {
			if (r && ord(r, 0) == R_OK && dev) dev.clock = n - mono();
			cb && cb();
		});
	});
}

// Grad als Text in Millionstel Grad, wie das Modul sie speichert, gerundet auf
// 5 Nachkommastellen (rund 1 m). Von Hand Eingetragenes kann alles sein: Komma
// gilt als Punkt, bei allem anderen null, und das Modul bekommt nichts davon.
function micro(s, limit) {
	s = replace(trim(s), ',', '.');
	if (!match(s, /^-?[0-9]{1,3}(\.[0-9]{1,20})?$/)) return null;
	let v = s * 100000.0;
	return v < -limit * 100000 || v > limit * 100000 ? null : int(v < 0 ? v - 0.5 : v + 0.5) * 10;
}

// Standort des Routers ins Modul. Geschrieben wird nur bei mehr als etwa 1 m
// Abweichung, denn das Modul legt ihn in seinem Flash ab.
function sync_position(self, cb) {
	if (length(self) < 44) return cb();
	let mlat = signed32(rd32(self, 36)), mlon = signed32(rd32(self, 40));
	let same = (a, b) => a != null && b != null && (a || b) &&
		mlat - a <= 10 && mlat - a >= -10 && mlon - b <= 10 && mlon - b >= -10;
	let set = (lat, lon, done) => cmd(chr(CMD_SET_LATLON) + le32(lat) + le32(lon), [ R_OK, R_ERR ], f => {
		let ok = f && ord(f, 0) == R_OK;
		if (ok) {
			info.loc_set = !!(lat || lon);
			if (info.loc_shared) { info.lat = lat / 1000000.0; info.lon = lon / 1000000.0; }
		}
		log(ok ? done : 'Position liess sich nicht setzen');
		cb();
	});

	// Nicht mehr freigegeben: nur loeschen, was vom Router stammt. Eine Position,
	// die jemand selbst im Modul eingetragen hat, bleibt.
	if (!LAT && !LON) {
		for (let h in HIDDEN)
			if (same(micro(h[0], 90), micro(h[1], 180)))
				return set(0, 0, 'Standort nicht mehr freigegeben, Position im Modul geloescht');
		return cb();
	}
	let lat = micro(LAT, 90), lon = micro(LON, 180);
	if (lat == null || lon == null) log('Standort des Routers unbrauchbar, Position des Moduls bleibt');
	if (lat == null || lon == null || (!lat && !lon) || same(lat, lon)) return cb();
	set(lat, lon, 'Position des Routers ins Modul uebernommen');
}

// So soll das Modul eingestellt sein, siehe neanderfunk/shoutbox.lua. Ein frisch geflashtes
// Modul ist danach fertig. Geschrieben wird nur, was abweicht, denn jede Aenderung geht in
// den Flash des Moduls. Neu starten muss es dafuer nicht.
let want = {};
try { want = json(env.SB_COMPANION || '{}'); } catch (e) { log('Einstellungen fuer das Modul unlesbar'); }

// Boards mit eigenem Sendeverstaerker: hoechster Wert fuer "set tx", bei dem am Antennenanschluss
// rund 26 dBm ankommen. Erlaubt sind 27 dBm ERP. Woher die Werte stammen, steht in docs/technik.md.
const TX_LIMIT = [
	[ /^Heltec V4/, 14 ],
	[ /^Heltec T096/, 13 ],
	[ /^Heltec Tracker V2/, 13 ],
	[ /^Heltec Tower V2/, 16 ],
	[ /^Meshnology W12/, 10 ],
	[ /^Station G2/, 6 ],
	[ /^Station G3/, 9 ],
	[ /^LilyGo T-Beam 1W/, 12 ],
	[ /^RAK 3401/, 17 ],
	[ /^Meshadventurer/, 16 ],
	[ /E22[ -]30dBm/, 16 ],
	[ /E22[ -]33dBm/, 1 ],
];

// Den Wio Tracker L1 gibt es mit und ohne 1-Watt-Verstaerker, beide melden denselben Namen.
// Nur der mit Verstaerker kennt radio.fem.txgain. Laesst sich das nicht fragen, gilt die Grenze.
const WIO_L1 = /^Seeed Wio Tracker L1/, WIO_L1_LIMIT = 8;

function tx_limit(cb) {
	let model = info.model || '';
	for (let entry in TX_LIMIT)
		if (match(model, entry[0])) return cb(entry[1]);
	if (!match(model, WIO_L1)) return cb(null);
	if (info.proto < 14) return cb(WIO_L1_LIMIT);
	cmd(chr(CMD_CLI) + 'get radio.fem.txgain', [ R_CLI, R_ERR ], f => {
		if (!f) return drop('keine Antwort beim Einrichten');
		cb(ord(f, 0) != R_CLI || match(substr(f, 1), /^> ?(on|off)/) ? WIO_L1_LIMIT : null);
	});
}

function provision(self, cb) {
	if (!want.provision || length(self) < 58) return cb();
	let steps = [], next;
	let near = (a, b, d) => a - b <= d && b - a <= d;
	let bad = (what, value) => log(`${what} "${value}" ungueltig, bleibt im Modul wie es ist`);
	let send = (frame, text, done, go) => cmd(frame, [ R_OK, R_ERR ], f => {
		if (!f) return drop('keine Antwort beim Einrichten');
		if (ord(f, 0) == R_OK) { log(`eingerichtet: ${text}`); done && done(); }
		else log(`nicht angenommen: ${text}`);
		go();
	});
	let set = (frame, text, done) => push(steps, go => send(frame, text, done, go));
	// Wert lesen, dann entscheiden. Kennt die Firmware ihn nicht, geht es einfach weiter.
	let compare = (frame, code, decide) => push(steps, go => cmd(frame, [ code, R_ERR ], f => {
		if (!f) return drop('keine Antwort beim Einrichten');
		if (ord(f, 0) != code) return go();
		let todo = decide(f);
		if (!todo) return go();
		cmd(todo[0], [ R_OK, R_ERR, R_CLI ], r => {
			if (!r) return drop('keine Antwort beim Einrichten');
			let ok = ord(r, 0) == R_OK || (ord(r, 0) == R_CLI && substr(r, 1, 2) == 'OK');
			log(`${ok ? 'eingerichtet' : 'nicht angenommen'}: ${todo[1]}`);
			go();
		});
	}));

	let name = `${want.name || ''}`, had = cstr(substr(self, 58));
	if (length(name) < 1 || length(name) > 31 || clean(name) != name || match(name, /[][\\:,?*]/)) bad('Name', name);
	else if (name != had) set(chr(CMD_SET_NAME) + name, `Name ${name}, bisher ${clean(had)}`, () => { radio.node = name; });

	let freq = int(want.freq * 1000 + 0.5), bw = int(want.bw * 1000 + 0.5), sf = int(want.sf), cr = int(want.cr);
	if (!(freq >= 863000 && freq <= 870000 && bw >= 7000 && bw <= 500000 && sf >= 5 && sf <= 12 && cr >= 5 && cr <= 8))
		bad('Funkwerte', `${want.freq},${want.bw},${want.sf},${want.cr}`);
	else if (!near(rd32(self, 48), freq, 1) || !near(rd32(self, 52), bw, 10) || ord(self, 56) != sf || ord(self, 57) != cr || info.repeat)
		// Ohne das Byte fuer Repeat am Ende schaltet die Firmware das Weiterleiten aus.
		set(chr(CMD_SET_RADIO) + le32(freq) + le32(bw) + chr(sf, cr), `Funkwerte ${freq / 1000.0} MHz, ${bw / 1000.0} kHz, SF${sf}, CR${cr}${info.repeat ? ', Repeat aus' : ''}`,
			() => { info.freq = freq / 1000.0; info.bw = bw / 1000.0; info.sf = sf; info.cr = cr; if (info.repeat) info.repeat = 0; });

	push(steps, go => tx_limit(limit => {
		let tx = min(int(want.tx), ord(self, 3)), text = '';
		if (!(tx >= -9 && tx <= 30)) { bad('Sendeleistung', want.tx); return go(); }
		if (limit != null && tx > limit) { tx = limit; text = `, begrenzt wegen Verstaerker im ${info.model}`; }
		if (tx == s8(ord(self, 2))) return go();
		send(chr(CMD_SET_TX, tx & 255), `Sendeleistung ${tx} dBm${text}`, () => { info.tx = tx; }, go);
	}));

	// Duty Cycle und Airtime Factor sind dasselbe: 10 % = Faktor 9
	let duty = +want.dutycycle, rx = int(want.rxdelay * 1000 + 0.5);
	if (!(duty >= 1 && duty <= 100 && rx >= 0 && rx <= 20000)) bad('Duty Cycle oder RX Delay', `${want.dutycycle}, ${want.rxdelay}`);
	else compare(chr(CMD_TUNING), R_TUNING, f => {
		let af = int(100000.0 / duty - 1000 + 0.5);
		if (near(rd32(f, 1), rx, 5) && near(rd32(f, 5), af, 5)) return null;
		return [ chr(CMD_SET_TUNING) + le32(rx) + le32(af), `Duty Cycle ${duty} %, RX Delay ${rx / 1000.0}` ];
	});

	let mode = int(want.path_hash_mode);
	if (!(mode >= 0 && mode <= 2)) bad('Path Hash Mode', want.path_hash_mode);
	else if (info.path_mode != null && info.path_mode != mode)
		set(chr(CMD_SET_HASHMODE, 0, mode), `Path Hash Mode ${mode}`, () => { info.path_mode = mode; });

	// Default-Region: Schluessel aus "#name", im Modul steht der Name ohne #
	let region = replace(`${want.region || ''}`, /^#/, '');
	if (!match(region, /^[A-Za-z0-9-]{1,29}$/)) { if (region) bad('Region', region); }
	else compare(chr(CMD_REGION), R_REGION, f => {
		let key = name_key('#' + region), field = region;
		if (cstr(substr(f, 1, 31)) == region && substr(f, 32, 16) == key) return null;
		while (length(field) < 31) field += '\0';
		return [ chr(CMD_SET_REGION) + field + key, `Region ${region}` ];
	});

	// Nur ueber die Befehlszeile der Firmware, ab Protokoll 14
	let cli = (key, value) => compare(chr(CMD_CLI) + `get ${key}`, R_CLI, f => {
		let is = match(substr(f, 1), /^> ?(.*)$/);
		return is && is[1] != value ? [ chr(CMD_CLI) + `set ${key} ${value}`, `${key} ${value}` ] : null;
	});
	if (info.proto >= 14) {
		cli('cad', want.cad ? 'on' : 'off');
		let owner = clean(`${want.owner || ''}`);
		if (owner && length(owner) <= 119) cli('owner.info', owner);
	}

	next = function() {
		let step = shift(steps);
		return step ? step(next) : cb();
	};
	next();
}

function hello(tries) {
	cmd(chr(CMD_APP_START, 0, 0, 0, 0, 0, 0, 0) + 'shoutbox', [ R_SELF ], f => {
		if (!f) {
			if (tries > 1) { dev.buf = ''; return hello(tries - 1); }
			return was_reset[dev.path] ? not_ours('kein MeshCore-Companion') : reset_module();
		}
		// Feste Felder bis zu den Funkwerten: 58 Byte, dahinter der Name.
		radio.node = clean(cstr(substr(f, 58)));
		let shared = ord(f, 45) != 0, lat = signed32(rd32(f, 36)) / 1000000.0, lon = signed32(rd32(f, 40)) / 1000000.0;
		// Eine Position, die das Modul nicht aussendet, zeigt auch die Seite nicht.
		info = {
			key: hexenc(substr(f, 4, 32)), tx: s8(ord(f, 2)), tx_max: ord(f, 3), loc_shared: shared,
			lat: shared ? lat : null, lon: shared ? lon : null, loc_set: !!(lat || lon),
			multi_acks: ord(f, 44), telemetry: ord(f, 46), manual_add: ord(f, 47) & 1,
			freq: rd32(f, 48) / 1000.0, bw: rd32(f, 52) / 1000.0, sf: ord(f, 56), cr: ord(f, 57),
		};
		cmd(chr(CMD_QUERY, 3), [ R_INFO ], i => {
			if (!i) return drop('keine Antwort auf die Geraeteabfrage');
			let count = length(i) >= 4 ? ord(i, 3) : 8;
			info.proto = ord(i, 1);
			if (length(i) >= 80) {
				info.contacts_max = ord(i, 2) * 2;
				info.channels_max = ord(i, 3);
				info.build = clean(cstr(substr(i, 8, 12)));
				info.model = clean(cstr(substr(i, 20, 40)));
				info.version = clean(cstr(substr(i, 60, 20)));
			}
			if (length(i) >= 82) { info.repeat = ord(i, 80); info.path_mode = ord(i, 81); }
			provision(f, () => sync_position(f, () => sync_time(() => setup_channels(min(count, 64)))));
		});
	});
}

// USB-Hersteller, deren Chips auf MeshCore-Boards sitzen: Espressif, Adafruit und Nordic
// (nRF52), Seeed, Raspberry Pi, dazu die Wandler CP210x und CH34x/CH910x. Alles andere
// bleibt unberuehrt, vor allem LTE-Modems, die auch als ttyUSB oder ttyACM erscheinen.
const VENDORS = [ '303a', '239a', '1915', '2886', '2e8a', '10c4', '1a86' ];

function maybe_board(path) {
	let base = `/sys/class/tty/${replace(path, /^.*\//, '')}/device/`;
	let id = fs.readfile(base + '../idVendor') || fs.readfile(base + '../../idVendor');
	return lc(trim(id || '')) in VENDORS;
}

connect = function() {
	// Ohne Kanaele gibt es fuer das Modul nichts zu tun
	if (dev || !USB || !length(CHANNELS)) return;
	let t = mono();
	for (let p in keys(strange)) if (!fs.access(p)) { delete strange[p]; delete bad_until[p]; }
	let list = DEVICE ? [ DEVICE ] : [ ...(fs.glob('/dev/ttyACM*') || []), ...(fs.glob('/dev/ttyUSB*') || []) ];
	for (let path in list) {
		if ((bad_until[path] || 0) > t || !fs.access(path) || (!DEVICE && !maybe_board(path))) continue;
		let fh = fs.open(path, 'r+');
		if (!fh) { bad_until[path] = t + 60; log(`${path}: ${fs.error()}`); continue; }
		if (!set_raw(fh, 115200)) { fh.close(); bad_until[path] = t + 60; log(`${path}: nicht einstellbar`); continue; }
		dev = { path, fh, buf: '', idle: 0, clock: 0 };
		dev.watch = uloop.handle(fh, on_readable, uloop.ULOOP_READ);
		return hello(3);
	}
};

// So lange (Sekunden) sendet der Router nach dieser Nachricht in keinem Kanal: Sendedauer geteilt durch
// Duty Cycle, bei 10 % also das Zehnfache. Auf ganze Sekunden, eine mehr, weil mono() abrundet.
hold = function(wire) {
	let sf = +(info.sf || want.sf || 8), bw = +(info.bw || want.bw || 62.5), cr = +(info.cr || want.cr || 8);
	let duty = min(100, max(1, +(want.dutycycle || 10)));
	let sym = (1 << sf) / (bw * 1000.0);
	// Kopf, Scope, Pfadlaenge, Kanal-Hash und MAC, dann Zeit, Typ und "Modul: Name: Text" in Bloecken zu 16 Byte
	let bytes = 9 + 16 * int((5 + length(radio.node) + 2 + length(wire) + 15) / 16);
	let bits = 8 * bytes - 4 * sf + 44, per = 4 * (sf - (sym > 0.016 ? 2 : 0));
	let air = (32 + 4.25 + 8 + max(0, int((bits + per - 1) / per)) * cr) * sym;
	return int(air * 100 / duty) + 2;
};

pump = function() {
	let t = mono();
	if (radio.state != 'ok' || t < air_free || length(filter(queue, q => q.busy))) return;
	// Die aelteste, deren Kanal wieder darf. Ein langsamer Kanal haelt so keinen schnellen auf.
	let q = filter(queue, q => t >= q.chan.next)[0];
	if (!q) return;
	if (q.tries >= 3) {
		q.m.state = 'failed';
		queue = filter(queue, x => x != q);
		return save(q.chan.area);
	}
	q.busy = true;
	air_free = t + hold(q.wire);
	q.chan.next = max(air_free, t + q.chan.gap);
	// Uhrzeit des Boards, wenn der Router keine hat. Nie zweimal dieselbe.
	let ts = max(now() || (mono() + dev.clock), (dev.last_ts || 0) + 1);
	dev.last_ts = ts;
	let send = () => cmd(chr(CMD_SEND_CHAN, 0, q.chan.idx) + le32(ts) + q.wire, [ R_OK, R_ERR ], f => {
		q.busy = false;
		if (f && ord(f, 0) == R_OK) {
			delete q.m.state;
			count_message(q.m);
			q.m.ts = now();
		}
		else { q.tries++; return; }
		queue = filter(queue, x => x != q);
		save(q.chan.area);
	});
	// Vorher koennte noch der Scope eines anderen Kanals gelten: ohne eigenen zuruecksetzen.
	let scope = q.chan.scope;
	if (!length(filter(CHANNELS, c => c.scope))) return send();
	// Der Scope steht nur im RAM des Moduls, deshalb vor jeder Sendung. Ohne ihn
	// ginge die Nachricht weiter hinaus als eingestellt, also dann lieber nicht senden.
	cmd(chr(CMD_SCOPE, 0) + (scope ? name_key('#' + scope) : ''), [ R_OK, R_ERR ], f => {
		if (f && ord(f, 0) == R_OK) return send();
		q.busy = false;
		q.tries++;
		if (f) log(`Scope ${scope || '(keiner)'} liess sich nicht setzen`);
	});
};

// --- Start ----------------------------------------------------------------

uloop.init();

if (length(filter(CHANNELS, c => !match(c.spec, /^#[A-Za-z0-9._-]{1,30}(\/[A-Za-z0-9-]{0,29}(\/[0-9]{0,4})?)?$/)))) {
	log('kein gueltiger Kanal eingestellt (shoutbox.main.channel, "#kanal", "#kanal/scope" oder "#kanal/scope/abstand")');
	exit(1);
}

let bus = ubus.connect();
if (!bus) { log('ubus nicht erreichbar'); exit(1); }
let obj = bus.publish('shoutbox', {
	post: {
		args: { area: '', name: '', text: '', client: '' },
		call: function(req) {
			let r;
			try { r = post(req.args); }
			catch (e) { log(`post: ${e}`); r = { e: 'bad' }; }
			req.reply(r);
		}
	}
});
if (!obj) { log(`ubus: ${ubus.error()}`); exit(1); }

if (ULA) domain = create_domain({
	ula: ULA, dev: 'br-client', node: HOST, keep: KEEP, hi: max(5, +(env.SB_HI || 300)), mono, log, label,
	check: d => {
		let name = trim(replace(clean(d.name), /[:@]/g, '')), text = clean(d.text), n = chars(name);
		if (n < NAME_MIN || n > NAME_MAX || !length(text) || chars(text) > LOCAL_CHARS) return null;
		return { id: next_id++, node: label(d.node), name, text, ts: now() ? now() - int(d.age / 1000) : 0 };
	},
	changed: () => { areas.domain.list = domain.list(); save('domain'); },
});
if (domain) areas.domain = { file: 'domain.json', rev: 0, list: [] };

for (let k in areas) save(k);

// Rest eines abgestuerzten Vorgaengers. Nicht im Startskript: Das laeuft auch bei
// laufendem Dienst noch einmal durch und naehme den Menueeintrag weg.
fs.unlink(`${OUT}/active`);
if (!NEED_MODULE) set_active(true);

let ticks = 0;
uloop.interval(1000, () => {
	ticks++;
	if (dev && !fs.access(dev.path)) drop('Board abgezogen');
	if (radio.state == 'ok') radio.last_seen = mono();
	else if (module_here && mono() - radio.last_seen > GRACE) {
		set_module(false);
		if (NEED_MODULE) set_active(false);
	}
	if (!dev && ticks % 3 == 1) connect();
	pump();
	domain?.tick();
	if (domain && ticks % 5 == 0) save_state();
	if (ticks % 60 == 9) sum_up();
	if (ticks % 10 == 0) refresh_live();
	if (ticks % 600 == 0 && radio.state == 'ok') refresh_info();
	if (ticks % 60 == 0) {
		sync();
		for (let k in keys(heard)) if (mono() - heard[k].last > HEARD_SEC) delete heard[k];
	}
	if (ticks % 3600 == 0 && radio.state == 'ok') sync_time();
	// Was im Kreis aufeinander verweist, etwa step() in sync(), gibt ucode nicht von allein frei.
	if (ticks % 3600 == 1800) gc();
});

uloop.run();
fs.unlink(`${OUT}/active`);
