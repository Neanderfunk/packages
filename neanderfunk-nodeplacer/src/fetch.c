// SPDX-License-Identifier: BSD-2-Clause
// SPDX-FileCopyrightText: 2017 Matthias Schiffer <mschiffer@universe-factory.net>
// SPDX-FileCopyrightText: 2017 Jan-Philipp Litza <janphilipp@litza.de>
// SPDX-FileCopyrightText: 2026 Neanderfunk / Eulenfunk
//
// nodeplacer-fetch: das nodeplacer-Manifest von einem der eingestellten
// Mirrors laden, Signaturen und Header pruefen und den geprueften Body (alles
// vor "---") auf stdout ausgeben.
//
// Abgeleitet vom Gluon-Autoupdater (packages-Feed, admin/autoupdater).
// Die ganze Policy liegt in /usr/sbin/nodeplacer (Lua); dieses Programm
// handelt nie selbst.
//
// Exit-Codes:
//   0  Manifest geprueft, Body auf stdout
//   1  Konfigurations- oder Aufruffehler
//   2  auf keinem Mirror ein Manifest (HTTP 404, Verbindungsfehler)
//   3  Manifest gefunden, aber abgelehnt: Signaturen, nicht unterstuetztes
//      FORMAT, DATE oder EXPIRES fehlt/ungueltig, abgelaufen. Kein weiterer
//      Mirror wird versucht.

#include "manifest.h"
#include "uclient.h"
#include "util.h"
#include "hexutil.h"

#include <libubox/uloop.h>
#include <ecdsautil/ecdsa.h>
#include <ecdsautil/sha256.h>
#include <uci.h>

#include <getopt.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>


#define MAX_LINE_LENGTH 2048
#define MAX_BODY_BYTES (256 * 1024)

/* Harte Obergrenze fuer das, was wir ueberhaupt von einem Mirror lesen.
 * MAX_BODY_BYTES begrenzt nur den Teil vor "---", das hier begrenzt also
 * auch den Rest. Ein echtes Manifest hat ein paar Kilobyte: 320 KiB sind
 * die Body-Grenze plus grosszuegig Platz fuer MAX_SIGNATURES Zeilen und auf
 * jedem unserer Links trotzdem in Momenten durch. */
#define MAX_MANIFEST_BYTES (320 * 1024)

/* Obergrenze fuer die Dauer eines ganzen Downloads (2 Minuten je Mirror).
 * Ohne sie haelt ein Mirror, der alle paar Sekunden eine Zeile schickt, den
 * Lauf und das Lock von nodeplacer beliebig lange fest, und jeder weitere
 * Lauf endet mit "another instance is running". */
#define MANIFEST_DEADLINE_MSEC 120000
#define STRINGIFY_(x) #x
#define STRINGIFY(x) STRINGIFY_(x)

static const char *const manifest_name = "nodeplacer.manifest";

enum exit_code {
	EXIT_VERIFIED = 0,
	EXIT_CONFIG = 1,
	EXIT_NO_MANIFEST = 2,
	EXIT_REJECTED = 3,
};

struct settings {
	unsigned long good_signatures;

	size_t n_mirrors;
	const char **mirrors;

	size_t n_pubkeys;
	ecc_25519_work_t *pubkeys;
};

/* -v: jeden Schritt der Suche melden, nicht nur ihr Ergebnis.
 *
 * Auf Dateiebene statt als Feld in struct settings, weil die beiden
 * Stellen, die noch waehrend des Empfangs "das ist kein Manifest"
 * entscheiden, im uclient-Callback liegen, der nur den Empfangskontext
 * bekommt.
 *
 * Es deckt genau die Klasse "dieser Mirror hat kein Manifest fuer uns" ab:
 * unerreichbar, 404, eine HTML-Seite, etwas zu Grosses. Das ist der normale
 * Zustand, solange nodeplacer nicht benutzt wird, also kommt im Default am
 * Ende eine einzige Zusammenfassung statt einer Zeile pro Mirror und
 * Schritt. Ein Manifest, das wirklich da, aber unbrauchbar ist (falsche
 * Signaturen, falsches FORMAT, abgelaufen), ist eine andere Klasse und
 * bleibt laut, auch ohne -v. */
static bool verbose;

struct recv_manifest_ctx {
	struct manifest m;
	char buf[MAX_LINE_LENGTH + 1];
	char *ptr;
	size_t received;
	bool too_long;
	bool too_big;
};


static void usage(void) {
	fputs("\n"
		"Usage: nodeplacer-fetch [options] [<mirror> ...]\n\n"
		"Downloads <mirror>/nodeplacer.manifest, verifies signatures and header\n"
		"and prints the verified part before '---' to stdout.\n\n"
		"Possible options are:\n"
		"  -h, --help           Show this help.\n\n"
		"  -v, --verbose        Report every mirror tried and why it had no manifest.\n"
		"                       Without it, a run that finds nothing anywhere says so in\n"
		"                       a single line: that is the normal state while nodeplacer\n"
		"                       is not in use, and this runs from cron on every node. A\n"
		"                       manifest that is there but unusable (bad signatures,\n"
		"                       unsupported FORMAT, expired) is reported either way.\n\n"
		"  <mirror> ...         Override the mirror URLs given in the configuration. If\n"
		"                       specified, these are not shuffled.\n\n"
		"Exit codes: 0 verified, 1 config error, 2 no manifest, 3 rejected.\n\n",
		stderr
	);
}


static void parse_args(int argc, char *argv[], struct settings *settings) {
	const struct option options[] = {
		{"help", no_argument, NULL, 'h'},
		{"verbose", no_argument, NULL, 'v'},
		{}
	};

	while (true) {
		int c = getopt_long(argc, argv, "hv", options, NULL);
		if (c < 0)
			break;

		switch (c) {
		case 'h':
			usage();
			exit(0);

		case 'v':
			verbose = true;
			break;

		default:
			usage();
			exit(EXIT_CONFIG);
		}
	}

	if (optind < argc) {
		settings->n_mirrors = argc - optind;
		settings->mirrors = safe_malloc(settings->n_mirrors * sizeof(char *));

		for (int i = optind; i < argc; i++)
			settings->mirrors[i - optind] = argv[i];
	}
}


/**** UCI ********************************************************************/

static unsigned long load_positive_number(struct uci_context *ctx, struct uci_section *s, const char *option) {
	const char *str = uci_lookup_option_string(ctx, s, option);
	if (!str) {
		fprintf(stderr, "nodeplacer-fetch: error: unable to load option '%s'\n", option);
		exit(EXIT_CONFIG);
	}

	char *end;
	unsigned long ret = strtoul(str, &end, 0);
	if (*end || !ret) {
		fprintf(stderr, "nodeplacer-fetch: error: invalid value for option '%s'\n", option);
		exit(EXIT_CONFIG);
	}

	return ret;
}

/* liefert NULL (und *len = 0), wenn die Option fehlt; beendet sich bei
 * einer Nicht-Liste */
static const char ** load_string_list(struct uci_context *ctx, struct uci_section *s, const char *option, size_t *len) {
	*len = 0;

	struct uci_option *o = uci_lookup_option(ctx, s, option);
	if (!o)
		return NULL;

	if (o->type != UCI_TYPE_LIST) {
		fprintf(stderr, "nodeplacer-fetch: error: invalid value for option '%s'\n", option);
		exit(EXIT_CONFIG);
	}

	size_t i = 0;
	struct uci_element *e;
	uci_foreach_element(&o->v.list, e)
		i++;

	*len = i;
	const char **ret = safe_malloc(i * sizeof(char *));

	i = 0;
	uci_foreach_element(&o->v.list, e)
		ret[i++] = e->name;

	return ret;
}

static void load_pubkeys(struct settings *settings, const char **pubkeys_str, size_t n) {
	settings->pubkeys = safe_malloc(n * sizeof(ecc_25519_work_t));
	settings->n_pubkeys = 0;

	for (size_t i = 0; i < n; i++) {
		ecc_int256_t pubkey_packed;
		if (!pubkeys_str[i] || !parsehex(pubkey_packed.p, pubkeys_str[i], 32) ||
		    !ecc_25519_load_packed_legacy(&settings->pubkeys[settings->n_pubkeys], &pubkey_packed)) {
			fprintf(stderr, "nodeplacer-fetch: warning: ignoring invalid public key '%s'\n",
				pubkeys_str[i] ? pubkeys_str[i] : "(null)");
			continue;
		}
		settings->n_pubkeys++;
	}
}

/* Die Section des Autoupdater-Branches, auf dem der Knoten gerade laeuft,
 * oder NULL */
static struct uci_section * autoupdater_branch(struct uci_context *ctx, const char **branch_name) {
	/* Kann zweimal auf demselben Kontext aufgerufen werden (Mirrors, dann
	 * Keys und Threshold); ein zweites uci_load() eines geladenen Pakets
	 * scheitert. */
	struct uci_package *ap = uci_lookup_package(ctx, "autoupdater");
	if (!ap && uci_load(ctx, "autoupdater", &ap) != UCI_OK)
		return NULL;

	struct uci_section *as = uci_lookup_section(ctx, ap, "settings");
	const char *branch = as ? uci_lookup_option_string(ctx, as, "branch") : NULL;
	struct uci_section *bs = branch ? uci_lookup_section(ctx, ap, branch) : NULL;
	if (!bs || strcmp(bs->type, "branch"))
		return NULL;

	if (branch_name)
		*branch_name = branch;

	return bs;
}

static void load_settings(struct settings *settings) {
	struct uci_context *ctx = uci_alloc_context();
	if (!ctx) {
		fputs("nodeplacer-fetch: error: failed to allocate UCI context\n", stderr);
		abort();
	}

	ctx->flags &= ~UCI_FLAG_STRICT;

	struct uci_package *p;
	struct uci_section *s;

	if (uci_load(ctx, "nodeplacer", &p) != UCI_OK) {
		fputs("nodeplacer-fetch: error: unable to load UCI package nodeplacer\n", stderr);
		exit(EXIT_CONFIG);
	}

	s = uci_lookup_section(ctx, p, "settings");
	if (!s || strcmp(s->type, "nodeplacer")) {
		fputs("nodeplacer-fetch: error: unable to load UCI settings\n", stderr);
		exit(EXIT_CONFIG);
	}

	if (settings->n_mirrors == 0) {
		settings->mirrors = load_string_list(ctx, s, "mirror", &settings->n_mirrors);
		/* Default (D-042): Ohne Mirrors in der Site-Konfiguration wird das
		 * Manifest neben dem Firmware-Manifest gesucht, auf den Mirrors des
		 * Autoupdater-Branches, auf dem dieser Knoten laeuft, demselben
		 * Branch, von dem Keys und Threshold ihren Default nehmen (D-031). */
		if (settings->n_mirrors == 0) {
			struct uci_section *bs = autoupdater_branch(ctx, NULL);
			if (bs)
				settings->mirrors = load_string_list(ctx, bs, "mirror", &settings->n_mirrors);
		}
		if (settings->n_mirrors == 0) {
			fputs("nodeplacer-fetch: error: no mirrors configured, and the autoupdater branch has none either\n", stderr);
			exit(EXIT_CONFIG);
		}
	}

	const char *own_threshold = uci_lookup_option_string(ctx, s, "good_signatures");

	size_t n_pubkeys_str;
	const char **pubkeys_str = load_string_list(ctx, s, "pubkey", &n_pubkeys_str);

	/* Vertrauensanker: Im Default wird die Steuerdatei mit den Keys und dem
	 * Threshold des Autoupdater-Branches geprueft, auf dem dieser Knoten
	 * laeuft. Wer eine Firmware fuer diesen Knoten freigeben darf, darf ihn
	 * auch verschieben. Die Site-Konfiguration kann beides ueberschreiben,
	 * sollte es aber meist nicht. */
	if (!own_threshold || n_pubkeys_str == 0) {
		const char *branch = NULL;
		struct uci_section *bs = autoupdater_branch(ctx, &branch);
		if (!bs) {
			fputs("nodeplacer-fetch: error: no autoupdater branch configured to take the keys "
			      "and the signature threshold from, and none given in the site configuration\n", stderr);
			exit(EXIT_CONFIG);
		}

		if (!own_threshold)
			settings->good_signatures = load_positive_number(ctx, bs, "good_signatures");

		if (n_pubkeys_str == 0)
			pubkeys_str = load_string_list(ctx, bs, "pubkey", &n_pubkeys_str);
	}

	if (own_threshold)
		settings->good_signatures = load_positive_number(ctx, s, "good_signatures");

	load_pubkeys(settings, pubkeys_str, n_pubkeys_str);
	free(pubkeys_str);

	if (settings->n_pubkeys < settings->good_signatures) {
		fprintf(stderr, "nodeplacer-fetch: error: only %zu valid public keys, but %lu signatures required\n",
			settings->n_pubkeys, settings->good_signatures);
		exit(EXIT_CONFIG);
	}

	/* die UCI-Strings werden von settings->mirrors referenziert; den
	 * Kontext am Leben halten */
}


/**** Download ****************************************************************/

/** Nimmt Daten von uclient an, zerlegt sie in Zeilen und gibt sie an
 * parse_line */
static void recv_manifest_cb(struct uclient *cl) {
	struct recv_manifest_ctx *ctx = uclient_get_custom(cl);
	char *newline;
	int len;

	if (ctx->too_long || ctx->too_big)
		return;

	while (true) {
		if (ctx->ptr - ctx->buf == MAX_LINE_LENGTH) {
			/* Im Default still wie die anderen Faelle "hier kein Manifest":
			 * Eine HTML-Seite von einem Catch-all kommt regelmaessig als eine
			 * sehr lange Zeile, das feuert also bei einem Mirror, der
			 * einfach kein Manifest hat. */
			if (verbose)
				fputs("nodeplacer-fetch: line exceeds the limit of " STRINGIFY(MAX_LINE_LENGTH) " characters, not a manifest\n", stderr);
			ctx->too_long = true;
			uclient_abort_request(cl);
			return;
		}
		len = uclient_read_account(cl, ctx->ptr, MAX_LINE_LENGTH - (ctx->ptr - ctx->buf));
		if (len <= 0)
			break;
		ctx->ptr[len] = '\0';

		ctx->received += (size_t)len;
		if (ctx->received > MAX_MANIFEST_BYTES) {
			if (verbose)
				fputs("nodeplacer-fetch: response exceeds " STRINGIFY(MAX_MANIFEST_BYTES) " bytes, not a manifest\n", stderr);
			ctx->too_big = true;
			uclient_abort_request(cl);
			return;
		}

		char *line = ctx->buf;
		while (true) {
			newline = strchr(line, '\n');
			if (newline == NULL)
				break;
			*newline = '\0';

			if (!parse_line(line, &ctx->m, MAX_BODY_BYTES)) {
				/* Body ueber der Grenze oder mehr Signaturzeilen, als ein
				 * Manifest haben darf. So oder so ist das keins von
				 * unseren, also aufhoeren zu lesen. */
				if (verbose)
					fputs("nodeplacer-fetch: body over " STRINGIFY(MAX_BODY_BYTES) " bytes or too many signatures, not a manifest\n", stderr);
				ctx->too_big = true;
				uclient_abort_request(cl);
				return;
			}
			line = newline + 1;
		}

		// Den Anfang der naechsten Zeile an den Anfang des Buffers
		// schieben. strcpy geht hier nicht, weil sich die
		// Speicherbereiche ueberlappen koennen!
		int n = strlen(line);
		memmove(ctx->buf, line, n);
		ctx->ptr = ctx->buf + n;
	}
}


/* Liefert einen Exit-Code; EXIT_NO_MANIFEST heisst "naechsten Mirror
 * versuchen" */
static enum exit_code fetch(const char *mirror, const struct settings *s) {
	enum exit_code ret = EXIT_NO_MANIFEST;
	struct recv_manifest_ctx ctx = { };
	ctx.ptr = ctx.buf;
	struct manifest *m = &ctx.m;

	char url[strlen(mirror) + strlen(manifest_name) + 2];
	sprintf(url, "%s/%s", mirror, manifest_name);

	if (verbose)
		fprintf(stderr, "nodeplacer-fetch: retrieving %s ...\n", url);

	ecdsa_sha256_init(&m->hash_ctx);
	int err_code = get_url(url, recv_manifest_cb, &ctx, -1, MANIFEST_DEADLINE_MSEC, NULL);

	/* Zuerst unser eigenes Urteil: Wenn wir mitten im Transfer aufgelegt
	 * haben, meldet get_url vielleicht eine Groessenabweichung, und das waere
	 * nur eine verwirrende Art, zu sagen, was wir schon entschieden
	 * haben. */
	if (ctx.too_long || ctx.too_big)
		goto out;

	if (err_code != 0) {
		/* Unerreichbar oder 404. Beides heisst "kein Manifest auf diesem
		 * Mirror", das ist der normale Zustand und darf nicht auf jedem
		 * Knoten jede Stunde eine Log-Zeile kosten: Die Reserve-Mirrors
		 * haben absichtlich kein DNS, einer davon trifft also bei jedem
		 * einzelnen Lauf zu. */
		if (verbose)
			fprintf(stderr, "nodeplacer-fetch: %s: %s\n", url, uclient_get_errmsg(err_code));
		goto out;
	}

	/* eine letzte Zeile ohne Zeilenumbruch gehoert noch zum Manifest */
	if (ctx.ptr != ctx.buf) {
		*ctx.ptr = '\0';
		parse_line(ctx.buf, m, MAX_BODY_BYTES);
	}

	/* Gar kein "---": Was zurueckkam, ist kein Manifest. Manche Webserver
	 * beantworten jeden Pfad mit 200 und einer HTML-Seite (Catch-all), ein
	 * Mirror ohne Manifest kann also aussehen wie einer mit einem
	 * kaputten. Als nicht vorhanden behandeln (still, weiter zum naechsten
	 * Mirror) statt als abgelehnt, was bei jedem Lauf geloggt wuerde. Ein
	 * echtes Manifest ohne Signaturen hat trotzdem den Trenner und wird
	 * unten abgelehnt.
	 *
	 * Der Exit-Code sagte schon "nicht vorhanden", aber die Warnung unten
	 * wurde trotzdem ausgegeben, still war der Fall also nur dem Namen
	 * nach: Am 18.09.2026 gemessen loggte jeder Knoten der Flotte das
	 * einmal pro Stunde, weil firmware.ffnef.de diesen Pfad mit 200 und
	 * einer HTML-Seite beantwortet. Hinter -v, damit sich ein wirklich
	 * falsch konfigurierter Mirror trotzdem von einem unterscheiden laesst,
	 * der einfach kein Manifest hat: von Hand, nicht in jedermanns
	 * Syslog. */
	if (!m->sep_found) {
		if (verbose)
			fprintf(stderr, "nodeplacer-fetch: %s is not a manifest (no \"---\" line)\n", url);
		goto out;
	}

	/* Es gibt einen Trenner, das hier gibt sich also als Manifest aus:
	 * Unparsbare Zeilen in seinem Signaturbereich sind meldenswert. Einmal,
	 * mit Anzahl, nie eine Zeile pro fehlerhafter Zeile, siehe garbage_sigs
	 * in manifest.h. */
	if (m->garbage_sigs)
		fprintf(stderr, "nodeplacer-fetch: warning: manifest %s has %zu unparsable line(s) in its signature area\n",
			url, m->garbage_sigs);

	/* Check manifest signatures */
	{
		ecc_int256_t hash;
		ecdsa_sha256_final(&m->hash_ctx, hash.p);
		ecdsa_verify_context_t ctxs[m->n_signatures];
		for (size_t i = 0; i < m->n_signatures; i++)
			ecdsa_verify_prepare_legacy(&ctxs[i], &hash, m->signatures[i]);

		long unsigned int good_signatures = ecdsa_verify_list_legacy(ctxs, m->n_signatures, s->pubkeys, s->n_pubkeys);
		if (good_signatures < s->good_signatures) {
			fprintf(stderr, "nodeplacer-fetch: warning: manifest %s only carried %lu valid signatures, %lu are required\n", url, good_signatures, s->good_signatures);
			ret = EXIT_REJECTED;
			goto out;
		}
	}

	/* Header pruefen (signiert, also erst jetzt) */
	if (!m->format_ok) {
		fprintf(stderr, "nodeplacer-fetch: warning: manifest %s has no or an unsupported FORMAT (supported: " MANIFEST_FORMAT ")\n", url);
		ret = EXIT_REJECTED;
		goto out;
	}

	if (!m->date_ok || !m->expires_ok) {
		fprintf(stderr, "nodeplacer-fetch: warning: manifest %s is missing DATE or EXPIRES\n", url);
		ret = EXIT_REJECTED;
		goto out;
	}

	if (m->expires <= m->date) {
		fprintf(stderr, "nodeplacer-fetch: warning: manifest %s has EXPIRES before DATE\n", url);
		ret = EXIT_REJECTED;
		goto out;
	}

	{
		time_t now = time(NULL);

		if (now < m->date) {
			/* Entweder ist das Manifest aus der Zukunft, oder unsere Uhr geht
			 * falsch. Wie der Autoupdater nehmen wir Letzteres an; kurz nach
			 * dem Boot hat NTP vielleicht einfach noch nicht synchronisiert,
			 * also auf den naechsten Lauf warten. */
			fputs("nodeplacer-fetch: warning: clock seems to be incorrect.\n", stderr);
			if (get_uptime() < 600) {
				ret = EXIT_NO_MANIFEST;
				goto out;
			}
		}
		else if (now > m->expires) {
			fprintf(stderr, "nodeplacer-fetch: warning: manifest %s expired\n", url);
			ret = EXIT_REJECTED;
			goto out;
		}
	}

	/* Geprueft: den Body an die Policy-Seite uebergeben */
	if (m->body_len) {
		fwrite(m->body, 1, m->body_len, stdout);
		fflush(stdout);
	}
	ret = EXIT_VERIFIED;

out:
	clear_manifest(m);
	return ret;
}


int main(int argc, char *argv[]) {
	struct settings s = { };
	parse_args(argc, argv, &s);

	bool external_mirrors = s.n_mirrors > 0;
	load_settings(&s);
	randomize();

	uloop_init();

	size_t mirrors_left = s.n_mirrors;
	while (mirrors_left) {
		const char **mirror = s.mirrors;
		size_t i = external_mirrors ? 0 : random() % mirrors_left;

		/* i Eintraege ungleich NULL weitergehen */
		while (true) {
			while (!*mirror)
				mirror++;

			if (!i)
				break;

			mirror++;
			i--;
		}

		enum exit_code ret = fetch(*mirror, &s);
		if (ret != EXIT_NO_MANIFEST) {
			/* geprueft oder gefunden und abgelehnt: keinen weiteren Mirror
			 * fragen */
			uloop_done();
			return ret;
		}

		/* Mirror hatte kein brauchbares Manifest: aus der Liste nehmen */
		*mirror = NULL;
		mirrors_left--;
	}

	uloop_done();

	/* Die eine Zeile, die ein ergebnisloser Lauf kosten darf. Alles, was
	 * hierher fuehrte (unerreichbare Mirrors, 404, Catch-all-HTML-Seiten), ist
	 * der normale Zustand, solange nodeplacer nicht benutzt wird, und bleibt
	 * hinter -v; das hier sagt, dass die Suche lief und nichts fand. Das ist
	 * eine Zeile pro Stunde wert, weil es auch belegt, dass der Mechanismus
	 * lebt. Sie geht nach stderr; /usr/sbin/nodeplacer gibt sie bei Exit 2
	 * als info ins Syslog weiter, nicht als Fehler (20.12.2026). */
	fprintf(stderr, "nodeplacer-fetch: no manifest on any of the %zu mirrors (-v says which and why)\n",
		s.n_mirrors);
	return EXIT_NO_MANIFEST;
}
