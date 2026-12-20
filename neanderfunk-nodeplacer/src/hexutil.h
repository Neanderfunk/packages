// SPDX-License-Identifier: BSD-2-Clause
// SPDX-FileCopyrightText: 2012 Nils Schneider <nils@nilsschneider.net>
#pragma once

#include <stdbool.h>
#include <stddef.h>


/* Wandelt eine Zeichenkette aus Hex-Ziffern um und legt sie in einem
 * uebergebenen Buffer ab. Damit die Funktion erfolgreich zurueckkehrt, muss
 * die dekodierte Zeichenkette genau in den Buffer passen.
 */
bool parsehex(void *buffer, const char *string, size_t len);
