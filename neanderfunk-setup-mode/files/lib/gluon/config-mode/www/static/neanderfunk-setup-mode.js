/* SPDX-FileCopyrightText: 2026 adorfer/Neanderfunk
   SPDX-License-Identifier: BSD-3-Clause

   One-page setup: counts changes per group, writes the state line of each
   collapsed group, opens groups from the side menu, refuses to submit while
   gluon-web-model marks a field invalid, and warns before leaving with
   unsaved changes. Dependencies and field checks stay gluon-web-model.js. */
(function () {
	'use strict';
	var T = window.nfText || {};
	var form = document.getElementById('nf-form');
	if (!form) return;
	var statusEl = document.getElementById('nf-status');
	var saveBtn = document.getElementById('nf-save');
	var submitting = false;

	/* Lebenszeichen bei Eingaben, hoechstens eins pro Minute: verlaengert die
	   kurze Frist, nach der der Setup-Mode in einem fremden Netz endet. */
	var lastAlive = 0;
	function alive() {
		var t = Date.now();
		if (t - lastAlive < 60000) return;
		lastAlive = t;
		var x = new XMLHttpRequest();
		x.open('GET', '/cgi-bin/alive?' + t);
		x.send();
	}
	['input', 'change', 'click', 'keydown', 'touchstart'].forEach(function (e) {
		document.addEventListener(e, alive, {passive: true});
	});

	function each(sel, root, fn) {
		Array.prototype.forEach.call((root || document).querySelectorAll(sel), fn);
	}
	function fmt(one, many, n) { return n === 1 ? one : many.replace('%d', n); }

	/* ---------- Werte und Aenderungen ---------- */
	function snap() {
		var o = {};
		each('input[name], select[name], textarea[name]', form, function (el) {
			var n = el.name, v;
			if (el.type === 'hidden' || el.type === 'submit') return;
			if (el.type === 'checkbox') v = el.checked ? el.value || '1' : '';
			else if (el.type === 'radio') v = el.checked ? el.value : '';
			else v = el.value;
			if (el.type === 'checkbox' || el.type === 'radio') {
				if (v) o[n] = (o[n] ? o[n] + '\n' : '') + v;
				else if (!(n in o)) o[n] = '';
			} else {
				o[n] = (n in o) ? o[n] + '\n' + v : v;
			}
		});
		return o;
	}
	function secOf(name) {
		var el = form.querySelector('[name="' + name.replace(/"/g, '\\"') + '"]');
		var s = el && el.closest('[data-sec]');
		return s ? s.getAttribute('data-sec') : null;
	}

	var initial = snap();
	var dirty = [];
	/* Nach einem abgelehnten Speichern zeigt die Seite die Eingaben, nicht
	   das Gespeicherte: Sie zu verlassen, verloere diese Eingaben genauso. */
	var rejected = !!document.getElementById('nf-problem');

	/* ---------- Zustandszeile der zugeklappten Gruppen ---------- */
	function rows(g) {
		var out = [];
		each('.row', g, function (r) { out.push(r); });
		return out;
	}
	function label(r) {
		var l = r.querySelector('.lbl');
		if (!l) return '';
		var c = l.cloneNode(true);
		each('.help', c, function (h) { h.remove(); });
		return c.textContent.trim();
	}
	function value(r) {
		var sel = r.querySelector('.ctl select');
		if (sel && sel.selectedIndex >= 0) return sel.options[sel.selectedIndex].text.trim();
		var radio = r.querySelector('.ctl input[type=radio]:checked');
		if (radio) return radio.closest('label').textContent.trim();
		var multi = [];
		each('.ctl label > input[type=checkbox]:checked', r, function (c) { multi.push(c.closest('label').textContent.trim()); });
		if (multi.length) return multi.join(' + ');
		var vals = [];
		each('.ctl input[type=text]', r, function (i) { if (i.value.trim()) vals.push(i.value.trim()); });
		return vals.join(', ');
	}
	function flagOn(r) {
		var c = r.querySelector('.ctl > input[type=checkbox]');
		return c && c.checked;
	}

	var special = {
		'wifi-config': function (g) {
			var parts = [];
			each('.nf-section', g, function (s) {
				var head = s.querySelector(':scope > .subhead');
				var client = s.querySelector('input[name$="_client_enabled"]');
				var mesh = s.querySelector('input[name$="_mesh_enabled"]');
				if (!head || (!client && !mesh)) return;
				var t = client && client.checked ? T.client : T.noclient;
				if (mesh && mesh.checked) t += ' + ' + T.mesh;
				/* Band kurz und mit Punkt ("2.4 GHz"), die Ueberschrift ist Gluons
				   "2,4GHz-WLAN" bzw. "2.4GHz WLAN". */
				var h = head.textContent.trim();
				var band = /2[.,]4/.test(h) ? '2.4 GHz' : /(^|\D)5\s*GHz/i.test(h) ? '5 GHz' : /(^|\D)6\s*GHz/i.test(h) ? '6 GHz' : h;
				parts.push(band + ': ' + t);
			});
			return parts.join(' · ');
		},
		/* Kurzform nur hier, im Formular bleiben Gluons lange Texte. */
		'network': function (g) {
			function v(name) {
				var s = g.querySelector('select[name$=".' + name + '"]');
				return s ? s.value : '';
			}
			var w4 = { dhcp: 'DHCP', 'static': T['static'], none: T.off }[v('ipv4')];
			var w6 = { dhcpv6: T.auto, 'static': T['static'], none: T.off }[v('ipv6')];
			var parts = [];
			if (w4) parts.push('IPv4 ' + w4);
			if (w6) parts.push('IPv6 ' + w6);
			return parts.join(' \u00b7 ');
		},
		'remote': function (g) {
			var ta = g.querySelector('textarea');
			var n = ta ? ta.value.split('\n').filter(function (l) { return l.trim(); }).length : 0;
			var keys = n ? fmt(T.keys1, T.keysN, n) : T.keys0;
			var rm = g.querySelector('input[name$=".nf_pwremove"]');
			var pw = g.querySelector('input[name$=".pw1"]');
			var st;
			if (rm && rm.checked) st = T.pwremove;
			else if (pw && pw.value) st = T.pwnew;
			else st = rm ? T.pwset : T.pwnone;
			return keys + ' \u00b7 ' + st;
		}
	};

	function summary(g) {
		var key = g.getAttribute('data-sec');
		if (special[key]) return special[key](g);
		var rs = rows(g);
		if (!rs.length) return '';
		/* Eine Gruppe, die mit einem An/Aus-Schalter beginnt: sein Zustand
		   und, wenn an, die ersten zwei Werte darunter. */
		if (rs[0].classList.contains('flag')) {
			if (!flagOn(rs[0])) return T.off;
			var more = [T.on];
			for (var i = 1; i < rs.length && more.length < 3; i++) {
				if (rs[i].classList.contains('flag') || rs[i].querySelector('input[type=password]')) continue;
				var v = value(rs[i]);
				if (v) more.push(v);
			}
			return more.join(' · ');
		}
		/* Sonst die ersten zwei Auswahlen mit ihren Labels. */
		var parts = [];
		for (var j = 0; j < rs.length && parts.length < 2; j++) {
			if (rs[j].classList.contains('flag')) continue;
			var val = value(rs[j]);
			if (val) parts.push((label(rs[j]) ? label(rs[j]) + ' ' : '') + val);
		}
		return parts.join(' · ');
	}

	function setStatus(text, cls) {
		statusEl.className = 'status' + (cls ? ' ' + cls : '');
		statusEl.innerHTML = '';
		if (cls === 'dirty') {
			var d = document.createElement('span');
			d.className = 'dot';
			statusEl.appendChild(d);
		}
		var s = document.createElement('span');
		s.textContent = text;
		statusEl.appendChild(s);
		fitStatus();
	}

	/* Eine Zeile fuer den Status: die Schrift in Stufen bis 11px
	   verkleinern, wo "7 Änderungen offen" neben dem Button umbrechen wuerde
	   (320px-Handys). */
	function fitStatus() {
		var s = statusEl.lastChild;
		if (!s) return;
		statusEl.style.fontSize = '';
		var size = parseFloat(getComputedStyle(statusEl).fontSize);
		var lh = function () { return parseFloat(getComputedStyle(s).lineHeight) || size * 1.3; };
		while (s.getBoundingClientRect().height > lh() * 1.4 && size > 11) {
			size -= 0.5;
			statusEl.style.fontSize = size + 'px';
		}
	}
	window.addEventListener('resize', fitStatus);

	function update() {
		var now = snap();
		var keys = {};
		Object.keys(initial).forEach(function (k) { keys[k] = 1; });
		Object.keys(now).forEach(function (k) { keys[k] = 1; });
		dirty = Object.keys(keys).filter(function (k) { return (initial[k] || '') !== (now[k] || ''); });
		var secs = {};
		dirty.forEach(function (k) { var s = secOf(k); if (s) secs[s] = true; });
		each('[data-dot]', null, function (d) { d.hidden = !secs[d.getAttribute('data-dot')]; });
		each('details.group', form, function (g) {
			var pill = g.querySelector('.changed-pill');
			if (pill) pill.hidden = !secs[g.getAttribute('data-sec')];
			var st = g.querySelector('.sum-state');
			if (st) st.textContent = summary(g);
		});
		if (submitting) return;
		if (!dirty.length) setStatus(T.nochanges);
		else setStatus(fmt(T.change1, T.changeN, dirty.length), 'dirty');
	}
	form.addEventListener('input', function () { setTimeout(update, 0); });
	form.addEventListener('change', function () { setTimeout(update, 0); });
	form.addEventListener('click', function () { setTimeout(update, 0); });

	/* ---------- Karte in einer Zeile, die verborgen war ---------- */
	// gluon-web-osm passt seine Karte bei "gluon-show" am Parent der Karte
	// an die Box an. gluon-web-model feuert dieses Event (ohne Bubbling) an
	// der Zeile, und unser Zeilen-Template legt die Karte eine Ebene tiefer
	// in .ctl, es kam also nie an: Eine Karte, die angelegt wurde, solange
	// "Knotenposition setzen" aus war, blieb nach dem Einschalten ohne
	// Kacheln, bis das Fenster seine Groesse aenderte (Firefox,
	// 30.09.2026). Das Event an den Parent der Karte weitergeben.
	document.addEventListener('gluon-show', function (e) {
		if (!e.target.querySelectorAll) return;
		each('.gluon-osm-map', e.target, function (m) {
			if (m.parentNode !== e.target) m.parentNode.dispatchEvent(new Event('gluon-show'));
		});
	}, true);

	/* ---------- side menu opens collapsed groups ---------- */
	each('a[data-open]', null, function (a) {
		a.addEventListener('click', function () {
			var t = document.querySelector(a.getAttribute('href'));
			if (t && t.tagName === 'DETAILS') t.open = true;
		});
	});

	/* ---------- problems: open, scroll, focus ---------- */
	function reveal(el) {
		var det = el.closest('details');
		if (det) det.open = true;
		el.scrollIntoView({ block: 'center', behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth' });
		var f = el.matches('input, select, textarea') ? el : el.querySelector('input:not([type=hidden]), select, textarea');
		if (f) f.focus({ preventScroll: true });
	}

	/* Enter in einem Textfeld drueckte sonst "Speichern & Neustarten". */
	form.addEventListener('keydown', function (e) {
		if (e.key === 'Enter' && e.target.tagName === 'INPUT' && e.target.type !== 'submit') e.preventDefault();
	});

	/* Passwort und Bestaetigung: gluon-web-model prueft jedes Feld fuer sich,
	   der Vergleich passiert erst auf dem Knoten. */
	function mismatches() {
		var out = [];
		each('input[name$=".pw2"]', form, function (p2) {
			var p1 = form.querySelector('input[name="' + p2.name.replace(/pw2$/, 'pw1') + '"]');
			var err = p2.closest('.row') && p2.closest('.row').querySelector('.err');
			if (err && !err.hasAttribute('data-text')) err.setAttribute('data-text', err.textContent);
			if (p1 && p1.value !== p2.value) {
				if (err) err.textContent = T.pwmismatch;
				out.push(p2);
			} else if (err) {
				err.textContent = err.getAttribute('data-text');
			}
		});
		return out;
	}

	/* Eine rote Zeile (aus einem abgelehnten Speichern oder vom Knoten)
	   verschwindet, sobald das Feld korrigiert ist: gluon-web-model prueft
	   bei keyup, blur und change, also direkt danach nachsehen. Nur nach
	   einer Eingabe, nie beim Laden, damit Fehler vom Knoten sichtbar
	   bleiben, bis jemand das Feld anfasst. */
	function recheck(e) {
		var r = e.target && e.target.closest && e.target.closest('.row.invalid');
		if (!r) return;
		setTimeout(function () {
			if (!r.querySelector('.gluon-input-invalid')) r.classList.remove('invalid');
		}, 0);
	}
	['keyup', 'change', 'focusout'].forEach(function (t) { form.addEventListener(t, recheck); });

	form.addEventListener('submit', function (e) {
		var bad = [];
		each('.gluon-input-invalid', form, function (el) { bad.push(el); });
		mismatches().forEach(function (el) { if (bad.indexOf(el) < 0) bad.push(el); });
		if (bad.length) {
			e.preventDefault();
			each('.row.invalid', form, function (r) { r.classList.remove('invalid'); });
			bad.forEach(function (el) { var r = el.closest('.row'); if (r) r.classList.add('invalid'); });
			reveal(bad[0]);
			setStatus(fmt(T.invalid1, T.invalidN, bad.length), 'bad');
			return;
		}
		submitting = true;
		saveBtn.disabled = true;
		setStatus(T.saving);
	});

	window.addEventListener('beforeunload', function (e) {
		if ((dirty.length || rejected) && !submitting) { e.preventDefault(); e.returnValue = ''; }
	});

	update();
	var first = form.querySelector('.row.invalid, .nf-msg-error');
	if (first) reveal(first);
})();
