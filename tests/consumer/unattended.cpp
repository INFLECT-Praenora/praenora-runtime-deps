// run_unattended() (unattended.h).
//
// The C runtime library of a Debug build on Windows (/MDd) shows a dialog when an assertion of the
// C or C++ runtime library fails, when a check of the debug heap or of /RTC1 fails and when abort()
// is called. The program then waits for an answer, and a test waits with it. Here such a report
// goes to stderr and ends the program. The runtime library is a DLL, so this also applies to the
// DLLs that the program loads afterwards.
#include "unattended.h"

#include <cstdio>

#if defined(_WIN32)
#include <crtdbg.h>
#include <stdlib.h>
#include <windows.h>

#if defined(_DEBUG)
namespace {

int __cdecl stop_on_report(int type, char* message, int* /*result*/) {
    if (type == _CRT_WARN) {
        return FALSE;
    }
    std::fprintf(stderr, "FAILED: report of the C runtime library: %s\n", message);
    std::fflush(stderr);
    // Not exit() or _exit(), which run code of the DLLs; the report may come from there.
    TerminateProcess(GetCurrentProcess(), 3);
    return TRUE;
}

}  // namespace
#endif
#endif

void run_unattended() {
    // Unbuffered: the output so far must not be lost when the program is ended.
    std::setvbuf(stdout, nullptr, _IONBF, 0);
#if defined(_WIN32)
    SetErrorMode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX | SEM_NOOPENFILEERRORBOX);
    _set_abort_behavior(0, _CALL_REPORTFAULT);
#if defined(_DEBUG)
    for (int type = _CRT_ERROR; type <= _CRT_ASSERT; ++type) {
        _CrtSetReportMode(type, _CRTDBG_MODE_FILE);
        _CrtSetReportFile(type, _CRTDBG_FILE_STDERR);
    }
    _CrtSetReportHook(stop_on_report);
#endif
#endif
}
