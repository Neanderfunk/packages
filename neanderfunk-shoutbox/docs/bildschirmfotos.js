// Bildschirmfotos der Doku nach docs/bilder: die echten Seiten mit erfundenen Daten, ohne Router.
// Aufruf: node docs/bildschirmfotos.js [Pfad zum Playwright-Modul] [Pfad zu Chromium]
const fs = require('fs'), path = require('path');
const { chromium } = require(process.argv[2] || 'playwright');
const WWW = path.join(__dirname, '../files/lib/shoutbox/www/'), OUT = path.join(__dirname, 'bilder/'), HOST = 'http://[fd12:3456:789a::1]:8869/';
const T = Math.floor(new Date('2026-12-29T18:40:00+01:00') / 1000), NODE = 'MUSTER-1234';
let id = 0;
const msg = (min, name, text, more) => ({ id: ++id, name, text, ts: T - min * 60, ...more });
const data = {
	local: [msg(42, 'Ben', 'Ist bei euch das Internet auch weg?'), msg(39, 'Anna', 'Ja, seit zehn Minuten. Das WLAN geht aber noch.'), msg(12, 'Ben', '@Anna dann schreiben wir hier weiter.')],
	domain: [msg(31, 'Cem', 'Hallo aus dem Süden!', { node: 'Musterhaus-Sued' }), msg(28, 'Ben', '@Cem hallo zurück aus der Schule.', { node: 'Musterschule', own: true }), msg(9, 'Dana', 'Im Bürgerhaus gibt es Tee.', { node: 'Buergerhaus' })],
	mesh: [msg(55, 'Funkfuchs', 'Guten Abend in die Runde', { node: '', hops: 2 }), msg(20, 'Ben', 'Test von der Shoutbox am Freifunk-Router', { node: NODE, own: true }), msg(18, 'Funkfuchs', '@Ben kommt an, über zwei Repeater', { node: '', hops: 2 }), msg(1, 'Anna', 'Grüße aus dem Freifunk-WLAN', { node: NODE, own: true, state: 'queued' })],
	mesh1: [],
};
const state = { run: 'x', active: true, radio: 'ok', node: NODE, send: true, channels: [{ area: 'mesh', name: '#neanderfunk' }, { area: 'mesh1', name: '#nrw' }],
	domain: '#99_muster', peers: 2, bytes: 147, chars: 160, queue: 1, queue_max: 5, revs: { local: 1, domain: 1, mesh: 1, mesh1: 1 } };
const heard = (name, snr, rssi, ago) => ({ id: name, name, snr, rssi, ago, n: 9 });
const status = { time: T, radio: 'ok', node: NODE, device: '/dev/ttyACM0', connected: 93600, clock: T, domain_name: '#99_muster', domain: [{ node: 'Musterhaus-Sued', ago: 40 }, { node: 'Buergerhaus', ago: 130 }],
	channels: [{ name: '#neanderfunk', idx: 1, scope: 'ffnef', gap: 10 }, { name: '#nrw', idx: 2, scope: 'de-nw', gap: 60 }], send: true, queue: 1,
	info: { key: '0123456789abcdef'.repeat(4), tx: 14, tx_max: 22, loc_shared: false, loc_set: false, telemetry: 0, manual_add: 1, freq: 869.618, bw: 62.5, sf: 8, cr: 8, proto: 14, contacts_max: 350, channels_max: 40, build: '03-Dec-2026', model: 'Heltec V4', version: 'v1.19.0', repeat: 0, path_mode: 2, channels_other: 1, region: 'de-nw', rx_delay: 0, airtime: 9, used_kb: 4, total_kb: 3169, rx_amp: true, contacts: 0 },
	live: { battery: 4120, uptime: 93700, errors: 0, queue: 0, noise: -104, rssi: -88, snr: 6.5, tx_air: 21, rx_air: 4100, recv: 4210, sent: 14, sent_flood: 14, sent_direct: 0, recv_flood: 4180, recv_direct: 30, recv_errors: 60 },
	heard: [heard('Wasserturm', 8, -78, 41), heard('Musterberg', -3.5, -101, 190), heard('Kirchturm Nord', -9.25, -108, 1500)],
	fun: { since: 86400, rx: 4210, msgs: 58, own: 14, ping: 2, pong: 1, test: 3, dm: 1, open: 37, other: 0, far: 9, quiet: 410, bars: [90, 60, 40, 30, 20, 25, 60, 120, 180, 210, 230, 220, 200, 190, 210, 240, 260, 300, 330, 310, 280, 250, 190, 130], packets: 3300, users: 21, writers: 17, channels: 34, repeaters: 48, echo: 3, hops: 4.2, top: { ts: T - 5400, rx: 330 } } };

(async () => {
	const b = await chromium.launch(process.argv[3] ? { executablePath: process.argv[3] } : {});
	const open = async (width, height, page, scale = 1.5) => {
		const c = await b.newContext({ locale: 'de-DE', timezoneId: 'Europe/Berlin', viewport: { width, height }, deviceScaleFactor: scale, colorScheme: 'light' }), g = await c.newPage();
		await g.addInitScript(`{ const D = Date, t = ${T}000; Date = class extends D { constructor(...a) { super(...(a.length ? a : [t])); } static now() { return t; } }; localStorage.setItem('name', 'Anna'); }`);
		await g.route('**/*', r => {
			const f = new URL(r.request().url()).pathname.slice(1) || 'index.html', j = f.match(/^data\/(.*)\.json$/)?.[1];
			if (j) return r.fulfill({ contentType: 'application/json', body: JSON.stringify(j === 'state' ? state : j === 'status' ? status : { run: 'x', rev: 1, list: data[j] }) });
			return fs.existsSync(WWW + f) ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: fs.readFileSync(WWW + f) }) : r.fulfill({ status: 404, body: '' });
		});
		await g.goto(HOST + page); await g.waitForTimeout(600);
		return g;
	};
	const g = await open(390, 690, '');
	for (const [tab, name] of [['local', 'lokal'], ['domain', 'domainfunk'], ['mesh', 'meshcore']]) { await g.click('#tab-' + tab); await g.waitForTimeout(150); await g.screenshot({ path: OUT + name + '.png' }); }
	await (await open(1100, 900, 'meshcore.html', 1)).screenshot({ path: OUT + 'status.png', fullPage: true });
	await b.close();
})().catch(e => { console.error(String(e).slice(0, 500)); process.exit(1); });
