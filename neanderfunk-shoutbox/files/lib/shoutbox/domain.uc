// SPDX-License-Identifier: BSD-3-Clause
// Gemeinsamer Bereich aller Shoutboxen einer Freifunk-Domain, ohne Server.
//
// JSON per UDP, nur von und zu Adressen aus dem ULA-Netz der Domain:
//   hi    an alle (Multicast) oder an einen: hier ist eine Shoutbox, diese Nachrichten habe ich
//   want  bitte schick mir diese Nachrichten
//   msg   eine Nachricht, einzeln an jeden Teilnehmer
//   ack   angekommen, sonst schickt der Absender noch einmal
// Niemand leitet weiter. Was fehlt, holt sich jeder nach dem naechsten "hi".
//
// Teilnehmer ist nur, von wem einzeln adressierte Pakete ankommen. Ein Rundruf allein
// genuegt nicht: Ob der Chat zwischen zwei Mesh-Wolken laeuft, entscheidet der Supernode,
// indem er diese Pakete durchlaesst oder nicht.
'use strict';

import * as fs from 'fs';
import * as uloop from 'uloop';

const GROUP = 'ff05::2:8080', PORT = 8080;
const PACKET_MAX = 2048;
const STORE_MAX = 50, KNOWN_MAX = 600;           // "hi" mit 50 Kennungen bleibt unter 1000 Byte
const PEERS_MAX = 64;
const AGE_MAX = 86400000;                        // Alter in Millisekunden, Aelteres nimmt niemand mehr an
const RETRY = [ 2, 4, 8 ];                       // Sekunden bis zur naechsten Wiederholung
const WANT_AGAIN = 5, WANT_TRIES = 3;            // Sekunden bis zur erneuten Bitte, wie oft
const PER_TICK = 10;                             // nachgereichte Nachrichten je Sekunde und Teilnehmer
// je Minute: Pakete eines Teilnehmers, neue Nachrichten eines Teilnehmers und von allen zusammen
const PEER_PACKETS = 200, PEER_NEW = 20, NEW_PER_MIN = 60;

const HEX_ID = /^[0-9a-f]{12}$/;

function random_id() {
	let f = fs.open('/dev/urandom'), id = hexenc(f.read(6));
	f.close();
	return id;
}

// Millisekunden, damit die Reihenfolge auf allen Routern dieselbe ist
function ms() {
	let c = clock(true);
	return c[0] * 1000 + int(c[1] / 1000000);
}

function same_net(a, b) {
	let x = iptoarr(a), y = iptoarr(b);
	if (length(x) != 16 || length(y) != 16) return false;
	for (let i = 0; i < 8; i++) if (x[i] != y[i]) return false;
	return true;
}

// o: ula, dev, node, keep, hi (Sekunden), mono(), log(), check(d) -> bereinigte Nachricht oder null,
//    changed() nach jeder Aenderung an list()
export function create(o) {
	let sock;
	try { sock = require('socket'); }
	catch (e) { o.log('ucode-mod-socket fehlt, kein gemeinsamer Bereich der Domain'); return null; }

	const run = random_id(), keep = min(STORE_MAX, o.keep);
	let tx, rx, on = false, open_failed = false;
	let peers = {}, store = [], known = {}, wanted = {}, pending = [], fresh = [];
	let next_hi = 0, greet = 0;

	function send(addr, d) {
		d.v = 1;
		d.run = run;
		tx?.send(sprintf('%J', d), 0, { address: addr, port: PORT });
	}

	function hi(addr, ask) {
		send(addr, { t: 'hi', node: o.node, ask, have: map(store, e => e.id) });
	}

	function send_msg(addr, e) {
		send(addr, { t: 'msg', id: e.id, node: e.m.node, name: e.m.name, text: e.m.text, age: max(0, ms() - e.born) });
	}

	function remember(id) {
		known[id] = true;
		if (length(known) <= KNOWN_MAX) return;
		let keepers = {};
		for (let e in store) keepers[e.id] = true;
		for (let k in slice(keys(known), 0, KNOWN_MAX / 6)) if (!keepers[k]) delete known[k];
	}

	// Nach Alter einsortieren, damit Nachgeholtes an der richtigen Stelle steht.
	function insert(id, m, age) {
		let born = ms() - age, i = length(store);
		remember(id);
		while (i > 0 && store[i - 1].born > born) i--;
		if (!i && length(store) >= keep) return false;
		splice(store, i, 0, { id, born, m });
		while (length(store) > keep) shift(store);
		return true;
	}

	function peer(addr) {
		let p = peers[addr], t = o.mono();
		if (!p) {
			if (length(peers) >= PEERS_MAX) return null;
			p = peers[addr] = { node: '', since: t, last: t, direct: null, asked: null, want: null, missed: 0, answered: -100, start: t, count: 0, fresh: 0, queue: [] };
		}
		if (t - p.start >= 60) { p.start = t; p.count = 0; p.fresh = 0; }
		if (++p.count > PEER_PACKETS) return null;
		p.last = t;
		return p;
	}

	// Kommen von dort einzeln adressierte Pakete an?
	function reachable(p) {
		return p.direct != null && o.mono() - p.direct <= o.hi * 3 + 60;
	}

	function on_hi(addr, p, d, to_all) {
		let t = o.mono(), missing = [], have = {};
		p.node = o.label(d.node);
		for (let id in slice(type(d.have) == 'array' ? d.have : [], 0, STORE_MAX)) {
			if (type(id) != 'string' || !match(id, HEX_ID)) continue;
			have[id] = true;
			if (known[id] || !reachable(p) || t - (wanted[id] ?? -100) < 5) continue;
			wanted[id] = t;
			push(missing, id);
		}
		if (length(missing)) {
			send(addr, { t: 'want', ids: missing });
			p.want = { ids: missing, at: t, tries: 0 };
		}
		// Auf einen Rundruf hin: Wem etwas fehlt, der erfaehrt es gleich. Und von Zeit zu Zeit
		// nachfragen, ob der andere noch direkt antwortet. Auf Einzelnes nur, wenn er fragt,
		// sonst antworten sich zwei endlos.
		let test = to_all && (p.direct == null || t - p.direct > o.hi / 2);
		let lacks = to_all && length(filter(store, e => !have[e.id])) > 0;
		if ((d.ask || test || lacks) && t - p.answered >= 2) {
			p.answered = t;
			if (test) p.asked ??= t;
			hi(addr, test);
		}
	}

	function on_msg(addr, p, d) {
		let t = o.mono(), id = d.id;
		if (type(id) != 'string' || !match(id, HEX_ID)) return;
		if (!known[id]) {
			let asked = wanted[id] != null;
			fresh = filter(fresh, x => t - x < 60);
			if (!asked && (p.fresh >= PEER_NEW || length(fresh) >= NEW_PER_MIN)) return;
			let m = type(d.age) == 'int' && d.age >= 0 && d.age <= AGE_MAX ? o.check(d) : null;
			if (!asked) { push(fresh, t); p.fresh++; }
			delete wanted[id];
			if (!m) remember(id);
			else if (insert(id, m, d.age)) o.changed();
		}
		send(addr, { t: 'ack', id });
	}

	function handle(addr, data, to_all) {
		if (!on || length(data) > PACKET_MAX || !same_net(addr, o.ula)) return;
		let d;
		try { d = json(data); } catch (e) { return; }
		if (type(d) != 'object' || d.v !== 1 || d.run === run) return;
		let p = peer(addr);
		if (!p) return;
		if (!to_all) { p.direct = o.mono(); p.asked = null; p.missed = 0; }
		if (d.t === 'hi') on_hi(addr, p, d, to_all);
		else if (to_all) return;
		else if (d.t === 'msg') on_msg(addr, p, d);
		else if (d.t === 'ack') { for (let q in pending) if (q.e.id === d.id) delete q.to[addr]; }
		else if (d.t === 'want' && type(d.ids) == 'array' && !length(p.queue))
			p.queue = filter(store, e => e.id in d.ids);
	}

	function readable(s, to_all) {
		return () => {
			for (let i = 0; i < 20; i++) {
				let r = s.recvmsg(PACKET_MAX + 1);
				if (!r) return;
				try { handle(r.address?.address || '', r.data, to_all); }
				catch (e) { o.log(`Domain-Paket: ${e}`); }
			}
		};
	}

	// Nach einem Netzwerk-Neustart ist die Mitgliedschaft weg, deshalb vor jedem Rundruf erneuern.
	function join_group() {
		rx.setopt(sock.IPPROTO_IPV6, sock.IPV6_ADD_MEMBERSHIP, { multiaddr: GROUP, interface: o.dev });
		tx.setopt(sock.IPPROTO_IPV6, sock.IPV6_MULTICAST_IF, o.dev);
	}

	function start() {
		// Die ULA kommt beim Hochfahren womoeglich erst nach uns.
		let make = addr => {
			let s = sock.create(sock.AF_INET6, sock.SOCK_DGRAM | sock.SOCK_NONBLOCK | sock.SOCK_CLOEXEC);
			if (s && s.bind({ address: addr, port: PORT })) return s;
			if (!open_failed) o.log(`UDP ${addr}: ${s ? s.error() : sock.error()}, neuer Versuch folgt`);
			open_failed = true;
			s?.close();
			return null;
		};
		let a = make(o.ula), b = a && make(GROUP);
		if (!b) { a?.close(); return false; }
		tx = a; rx = b;
		tx.setopt(sock.IPPROTO_IPV6, sock.IPV6_MULTICAST_HOPS, 1);
		tx.setopt(sock.IPPROTO_IPV6, sock.IPV6_MULTICAST_LOOP, false);
		uloop.handle(tx, readable(tx, false), uloop.ULOOP_READ);
		uloop.handle(rx, readable(rx, true), uloop.ULOOP_READ);
		return true;
	}

	return {
		list: () => map(store, e => e.m),
		peers: () => map(filter(keys(peers), a => reachable(peers[a])), a => ({ node: peers[a].node, ago: o.mono() - peers[a].last })),
		count: () => length(filter(values(peers), reachable)),
		enable: v => {
			if (v && !on) { greet = 3; next_hi = 0; }
			on = v;
		},
		post: m => {
			let e = { id: random_id(), born: ms(), m }, to = {};
			insert(e.id, m, 0);
			for (let addr, p in peers) if (reachable(p)) { to[addr] = true; send_msg(addr, e); }
			push(pending, { e, to, tries: 0, next: o.mono() + RETRY[0] });
			o.changed();
		},
		tick: () => {
			let t = o.mono();
			if (!on || (!tx && !start())) return;
			if (t >= next_hi) {
				// Beim Start dreimal kurz nacheinander, dann im Takt, etwas gestreut
				let ask = greet > 0;
				if (ask) greet--;
				next_hi = t + (greet > 0 ? 4 : o.hi + ord(fs.readfile('/dev/urandom', 1), 0) % max(1, o.hi / 10));
				join_group();
				hi(GROUP, ask);
			}
			for (let q in pending) {
				if (t < q.next || q.tries >= length(RETRY)) continue;
				for (let addr in keys(q.to)) if (peers[addr]) send_msg(addr, q.e); else delete q.to[addr];
				q.next = t + (RETRY[++q.tries] || 0);
				// Keine Antwort mehr: erst nach dem naechsten Rundruf wieder versuchen
				if (q.tries >= length(RETRY)) for (let addr in keys(q.to)) if (peers[addr]) peers[addr].direct = null;
			}
			pending = filter(pending, q => length(q.to) && q.tries < length(RETRY));
			// Zweimal hintereinander keine Antwort auf unsere Nachfrage: nicht mehr erreichbar
			for (let addr, p in peers)
				if (p.asked != null && t - p.asked >= 5) { p.asked = null; if (++p.missed >= 2) p.direct = null; }
			for (let addr, p in peers)
				for (let i = 0; i < PER_TICK && length(p.queue); i++) send_msg(addr, shift(p.queue));
			// Gebeten, aber nicht alles angekommen: noch einmal, nicht erst nach dem naechsten Rundruf
			for (let addr, p in peers) {
				if (!p.want || t - p.want.at < WANT_AGAIN) continue;
				let ids = filter(p.want.ids, id => !known[id]);
				if (!length(ids) || ++p.want.tries >= WANT_TRIES) { p.want = null; continue; }
				p.want.ids = ids;
				p.want.at = t;
				for (let id in ids) wanted[id] = t;
				send(addr, { t: 'want', ids });
			}
			let gone = filter(keys(peers), a => t - peers[a].last > o.hi * 3 + 60);
			for (let a in gone) delete peers[a];
			for (let id in filter(keys(wanted), k => t - wanted[k] > 60)) delete wanted[id];
			return length(gone) > 0;
		},
	};
};
