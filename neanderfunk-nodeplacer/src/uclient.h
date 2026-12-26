// SPDX-License-Identifier: BSD-2-Clause
// SPDX-FileCopyrightText: 2017 Jan-Philipp Litza <janphilipp@litza.de>
#pragma once


#include <libubox/uclient.h>
#include <sys/types.h>


struct uclient_data {
	/* Daten, die der Aufrufer uebergeben und in eigenen Callbacks nutzen
	 * kann */
	void *custom;
	/* Daten, die die uclient-Callbacks nutzen */
	int retries;
	int err_code;
	ssize_t downloaded;
	ssize_t length;
};

inline struct uclient_data * uclient_data(struct uclient *cl) {
	return (struct uclient_data *)cl->priv;
}

inline void * uclient_get_custom(struct uclient *cl) {
	return uclient_data(cl)->custom;
}


ssize_t uclient_read_account(struct uclient *cl, char *buf, int len);

/* Die laufende Anfrage aus einem Read-Callback heraus stoppen.
 *
 * Der Manifest-Parser kann oft lange vor dem Ende eines Transfers sagen,
 * dass das Ankommende kein Manifest sein kann. Er soll dann auflegen statt
 * weiterzulesen, damit nie die Gegenseite entscheidet, wie lange ein Lauf
 * dauert.
 *
 * get_url() liefert danach 0; der Aufrufer weiss aus seinem eigenen State,
 * warum er abgebrochen hat. */
void uclient_abort_request(struct uclient *cl);

/* deadline_msec begrenzt die Dauer der ganzen Uebertragung samt
 * Verbindungsaufbau und Weiterleitungen. TIMEOUT_MSEC in uclient.c begrenzt
 * nur die Pause zwischen zwei Reads. */
int get_url(const char *url, void (*read_cb)(struct uclient *cl), void *cb_data, ssize_t len, int deadline_msec, const char *firmware_version);
const char *uclient_get_errmsg(int code);
int uclient_interrupted_signal(int code);
