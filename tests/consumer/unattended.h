// For the programs of the test bundle.consumer, which run where nobody can answer a dialog
// (unattended.cpp).
#ifndef PRAENORA_DEPS_UNATTENDED_H
#define PRAENORA_DEPS_UNATTENDED_H

// Makes the program print its output at once and, on Windows, end with an error message on stderr
// where the runtime libraries or the system would show a dialog. Call it first in main.
void run_unattended();

#endif
