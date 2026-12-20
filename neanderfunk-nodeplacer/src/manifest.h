// SPDX-License-Identifier: BSD-2-Clause
// SPDX-FileCopyrightText: 2017 Jan-Philipp Litza <janphilipp@litza.de>
// SPDX-FileCopyrightText: 2026 Neanderfunk / Eulenfunk
// Abgeleitet vom Manifest-Parser des Gluon-Autoupdaters. Das
// nodeplacer-Manifest behaelt den Rahmen (Header-Zeilen, Body, "---",
// Signaturen), traegt aber Knoten-Eintraege statt Image-Zeilen; die werden
// hier nicht ausgewertet, nur gehasht und fuer die Lua-Seite gepuffert.
#pragma once


#include <ecdsautil/ecdsa.h>
#include <ecdsautil/sha256.h>

#include <stdbool.h>
#include <stddef.h>
#include <time.h>


#define MANIFEST_FORMAT "1"


struct manifest {
	bool sep_found:1;
	bool format_ok:1;
	bool format_seen:1;
	bool date_ok:1;
	bool expires_ok:1;
	time_t date;
	time_t expires;

	/* alles vor dem Trenner, woertlich, mit Zeilenumbruch abgeschlossen */
	char *body;
	size_t body_len;
	size_t body_size;

	size_t n_signatures;
	ecdsa_signature_t **signatures;
	ecdsa_sha256_context_t hash_ctx;

	/* Zeilen im Signaturbereich, die kein Hex sind. Gezaehlt und einmal mit
	 * dieser Anzahl gemeldet statt mit je einer Log-Zeile: Was ein Mirror
	 * schickt, entscheiden nicht wir, also muss es die Menge Log sein, die er
	 * verursachen kann. */
	size_t garbage_sigs;
};


/* Ein Manifest traegt hoechstens so viele Signaturen. Die Pruefung braucht nie
 * mehr, als es Public Keys gibt, und das ist eine Handvoll, und jede
 * Signaturzeile kostet eine Allokation. */
#define MAX_SIGNATURES 64


void clear_manifest(struct manifest *m);

/* Falsch heisst "aufhoeren, daraus kann kein Manifest von uns werden": Der
 * Body ueberschritte max_body Bytes, oder es gibt mehr Signaturen als
 * MAX_SIGNATURES. */
bool parse_line(char *line, struct manifest *m, size_t max_body);
