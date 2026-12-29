// The program praenora_deps_zarr_consumer of the test bundle.consumer: praenora_deps_zarr_consumer
// <directory> runs the checks of the library praenora_deps_zarr_consumer_library (zarr.cpp) in an
// empty directory. It exits with 1 if any check fails.
#include <cstdio>

#include "unattended.h"

#if defined(_WIN32)
extern "C" __declspec(dllimport) int check_zarr(const char* directory);
#else
extern "C" int check_zarr(const char* directory);
#endif

int main(int argc, char** argv) {
    run_unattended();
    if (argc != 2) {
        std::fprintf(stderr, "usage: %s <directory>\n", argv[0]);
        return 2;
    }
    const int failures = check_zarr(argv[1]);
    std::printf("%d zarr check(s) failed\n", failures);
    return failures == 0 ? 0 : 1;
}
