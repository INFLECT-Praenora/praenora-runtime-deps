# Building the dependencies

This guide is for developers who build the dependency bundle of the
[Praenora runtime](https://github.com/INFLECT-Praenora/praenora-runtime) on their own machine. What
the bundle holds, and how the runtime consumes it, is in [outputs.md](outputs.md); how GitHub
Actions builds the bundles and how they are published is in [releasing.md](releasing.md).

## Requirements

- CMake 3.24 or newer and Ninja: the build tools of the Praenora runtime.
- A C and C++ compiler of one toolchain: AppleClang on macOS (AppleClang 17 and 21 are verified),
  GCC or Clang on Linux (GCC 13 is verified), MSVC of Visual Studio 2022 on Windows (toolset 143
  is verified). TensorStore needs GCC 12, Clang 16, AppleClang 15 or MSVC 19.42 (Visual Studio
  2022 version 17.12) or later; configuration stops with an older one. The Praenora runtime links
  the bundle's static libraries, so build the bundle with the compiler that builds the runtime, or
  an older one of the same family.
- Python 3.11 or newer, as a tool of the build only: TensorStore's build files are generated with
  it, and LLVM's configuration requires Python 3. The bundle neither holds nor needs Python
  ([outputs.md](outputs.md#layout)), and the build does not use the interpreter of
  praenora-runtime-pyenv. Configuration prints the interpreter it found; `Python3_EXECUTABLE`
  names another one.
- Git, to fetch the submodules and to record their commits in the manifest.
- Disk space, measured for a Linux x86-64 Release build: 2.7 GB for the sources (fetched without
  history), 2.1 GB for the build tree, 0.6 GB for the bundle and 103 MB for its archive.

Nothing else is needed: every library of the bundle is built from the submodules. The build itself
never uses the network.

## Getting the sources

The upstream sources are submodules under `external/`; libroadrunner-deps has submodules of its
own. Fetch them all, without history:

```sh
git submodule update --init --recursive --depth 1
```

or clone with them:

```sh
git clone --recurse-submodules --shallow-submodules https://github.com/INFLECT-Praenora/praenora-runtime-deps.git
```

Configuration stops with a message when a submodule is missing.

## Presets

Each preset builds one configuration for one platform into `build/<preset>` and writes the bundle to
`install/<preset>`. Both directories are ignored by git.

| Preset | Platform | Build type | Status |
|---|---|---|---|
| `macos-arm64-release` | macOS arm64 | Release | Verified |
| `macos-arm64-debug` | macOS arm64 | Debug | Not yet verified |
| `linux-x64-release` | Linux x86-64 | Release | Verified without Eigen |
| `linux-x64-debug` | Linux x86-64 | Debug | Not yet verified |
| `windows-x64-release` | Windows x86-64 | Release | Verified without Eigen |
| `windows-x64-debug` | Windows x86-64 | Debug | Verified without TensorStore and Eigen |

GitHub Actions builds and checks `linux-x64-release`, `macos-arm64-release`, `windows-x64-release`
and `windows-x64-debug` for every pull request to `main`, on fixed runner images
([releasing.md](releasing.md#the-workflow)).

On macOS and Linux, the Praenora runtime links a Release bundle in each of its build types, as it
links libRoadRunner's Release binaries; on macOS, a Debug build of the runtime is verified with a
Release bundle. On Windows, the runtime's build type must match the bundle's, because Debug and
Release builds use different C runtime libraries (`/MDd` and `/MD`).

```sh
cmake --preset macos-arm64-release
cmake --build --preset macos-arm64-release
ctest --preset macos-arm64-release
cmake --build --preset macos-arm64-release --target package
```

The build runs the upstream builds one after another, each with the full parallelism of its own
Ninja build, and prints their output as they run. A Release build on a 10-core Apple silicon
machine took 12 minutes before the bundle held TensorStore, whose build took 2 minutes on 16 cores
(Linux x86-64). Building again checks each upstream build for changes; a second build without
changes took 22 seconds on the first machine and 47 seconds on the second.

Settings of one machine, such as a compiler launcher, go into a `CMakeUserPresets.json` (ignored by
git) whose presets inherit the presets above.

## Options

| Cache variable | Default | Meaning |
|---|---|---|
| `CMAKE_INSTALL_PREFIX` | `install/<preset>` (`<build>/install` without a preset) | The bundle directory. The build writes the bundle there; there is no separate install step. |
| `CMAKE_OSX_DEPLOYMENT_TARGET` | `14.0` | The oldest macOS the bundle supports (macOS only). 14.0 matches the upstream release binaries the Praenora runtime was first verified with. The runtime must use the same target or a newer one. |
| `CMAKE_OSX_ARCHITECTURES` | `arm64` in the macOS presets | One architecture. libRoadRunner builds for x86_64 when this is empty, so the build sets it to the host's architecture when no preset does. |
| `PRAENORA_DEPS_LLVM_TARGETS` | `host` | `LLVM_TARGETS_TO_BUILD` of the LLVM build. libRoadRunner initializes the native target only. `all`, the upstream default, builds every target and takes longer. |
| `CMAKE_C_COMPILER_LAUNCHER`, `CMAKE_CXX_COMPILER_LAUNCHER` | empty | Passed to every upstream build, for example `ccache`. |

## What the build does

`CMakeLists.txt` is a superbuild: each upstream project is an external project
([`cmake/PraenoraDepsUpstreams.cmake`](../cmake/PraenoraDepsUpstreams.cmake)) built from its
submodule. Every upstream build gets the same compilers, build type, architecture and deployment
target, position-independent code (the Praenora runtime links the static libraries into shared
provider libraries) and the library directory `lib`. CMake's user package registry is not
searched, so packages registered on the build machine are not found, and installation messages
name only the files that changed, and Eigen's header `Eigen/Version`, which each installation of
Eigen writes twice.

1. **LLVM** (`external/llvm`, the `llvm` directory of sys-bio's LLVM 13 fork) installs into
   `<bundle>/llvm`. The pinned commit is the head of the fork's branch `release/13.x`: the tag
   `v13.1` and the fork's fix for GCC 13, without which `llvm/Support/Signals.h` does not compile
   with GCC 13 (it uses `uintptr_t` without including `<cstdint>`). It keeps the fork's defaults
   except: the target list (`PRAENORA_DEPS_LLVM_TARGETS`), and the optional host libraries
   libxml2, libedit, libpfm, Z3, zlib, terminfo and the language bindings, which are turned off so
   that the bundle does not depend on what the build machine has installed. libRoadRunner links
   none of them.
2. **libroadrunner-deps** (`external/libroadrunner-deps`) builds libSBML, SUNDIALS, POCO,
   SBMLNetwork, CLAPACK, NLEQ1, NLEQ2, rr-libstruct, expat, zlib, bzip2, NuML and libSEDML with its
   defaults, and installs into the build tree (`work/libroadrunner-deps/install`).
3. **libRoadRunner** (`external/roadrunner`) is built against both, with its C and C++ libraries
   only (no tests, plugins, Python or Java bindings, examples, applications or documentation), and
   installs into `<bundle>/roadrunner`. Its installation copies libroadrunner-deps into the same
   directory, as its release binaries do.
4. **libAntimony** (`external/antimony`) is built against libroadrunner-deps, without QTAntimony,
   Python, Julia, CellML or its tests, and installs into `<bundle>/antimony`.
5. **nlohmann/json** (`external/nlohmann-json`), header-only, installs into
   `<bundle>/json-schema-validator` with its defaults and without its tests. The options that
   change the names of its symbols, such as `JSON_Diagnostics`, keep their defaults, as in the
   Praenora runtime.
6. **json-schema-validator** (`external/json-schema-validator`) is built as a static library
   against that nlohmann/json, without its tests or examples, and installs into the same
   directory. Its build downloads nlohmann/json when it does not find it; the build sets
   `FETCHCONTENT_FULLY_DISCONNECTED`, which makes that an error.
7. **jsoncons** (`external/jsoncons`), header-only, installs its headers and its CMake package
   into `<bundle>/jsoncons` with its defaults and without its tests. It does not use
   nlohmann/json.
8. **Eigen** (`external/eigen`), header-only, installs its headers and its CMake package into
   `<bundle>/eigen`. These options differ from its defaults:
   - `EIGEN_BUILD_TESTING`, `EIGEN_BUILD_BLAS`, `EIGEN_BUILD_LAPACK`, `EIGEN_BUILD_DOC` and
     `EIGEN_BUILD_DEMOS` are off, because the bundle needs only the headers. Eigen does not use the
     BLAS and LAPACK libraries that its build offers.
   - `EIGEN_BUILD_PKGCONFIG` is off: `eigen3.pc` names the bundle's directory by its absolute path,
     which is wrong once the bundle is moved.
   - `EIGEN_PRERELEASE_VERSION` is empty. Eigen's build writes the installed header `Eigen/Version`
     anew, and without this value the header gives the version of the release as `5.0.1-dev`.
   - `CMAKE_EXPORT_PACKAGE_REGISTRY` is off. Otherwise Eigen's build registers its build tree in the
     user's CMake package registry (`~/.cmake/packages`, or the registry on Windows).
9. **TensorStore** (`external/tensorstore`) is built with the sources of nine other submodules,
   against the nlohmann/json above, and installs into `<bundle>/tensorstore`
   ([TensorStore](#tensorstore)).
10. **The bundle step** ([`cmake/PraenoraDepsBundle.cmake`](../cmake/PraenoraDepsBundle.cmake))
    reads the versions the installed files report and stops when one of LLVM, libRoadRunner,
    libAntimony, nlohmann/json, json-schema-validator, jsoncons, Eigen and TensorStore differs from
    [`cmake/PraenoraDepsVersions.cmake`](../cmake/PraenoraDepsVersions.cmake), or when an object
    file path below `build/<preset>/work` is longer than `PRAENORA_DEPS_LONGEST_OBJECT_PATH` there
    (on Windows, configuration checks the build tree's path with that length,
    [Platform notes](#platform-notes)).
    It records the commit of this repository and of each submodule, copies this repository's
    `LICENSE` and the license files that `cmake/PraenoraDepsVersions.cmake` lists for each
    component, from its submodule or from this repository's `licenses/`, into the bundle's
    `licenses/` (and stops when one is missing), and writes the manifest
    `praenora-runtime-deps.json` and the CMake package `PraenoraRuntimeDeps` into the bundle.

The target `package` builds everything, then archives the bundle with CPack
([`cmake/PraenoraDepsPackage.cmake`](../cmake/PraenoraDepsPackage.cmake)).

### TensorStore

TensorStore is built with Bazel upstream. Its CMake build is generated from the Bazel files by a
Python program in its sources (`tools/cmake/bazel_to_cmake`) each time the build is configured. By
default it builds every driver, downloads about 40 dependencies and has no installation rules;
TensorStore's own GitHub Actions workflow does not build it with CMake. The files in
[`cmake/tensorstore`](../cmake/tensorstore) adapt it without a change to the submodule:

- **`bazel_to_cmake.cmake`** takes the place of the TensorStore module of the same name, because
  the build passes this directory as `CMAKE_MODULE_PATH` and CMake searches it first. It includes
  TensorStore's module and runs its generator for the selected targets only.
- **`PraenoraDepsTensorstoreRules.cmake`** adjusts the generated files, supplies the sources of
  the dependencies and includes the generated files. The adjustments remove what the selected
  targets do not use but the generated files ask for: protobuf definitions, the program `patch`,
  Abseil's test helpers (which need GoogleTest) and the riegeli packages that need OpenSSL,
  protobuf, bzip2 or xz. Configuration stops when the text that an adjustment replaces is not
  there.
- **`PraenoraDepsTensorstorePackage.cmake`** follows the link dependencies of the selected targets,
  combines the object files of about 300 static libraries into two, selects the headers and
  installs them with a CMake package ([outputs.md](outputs.md#tensorstore)). Configuration stops
  when a target requires a compile definition, a compiler or linker option or a package of its
  consumers that this file does not know.

The options passed to the build, in `cmake/PraenoraDepsUpstreams.cmake`:

| Option | Value | Reason |
|---|---|---|
| `PRAENORA_DEPS_TENSORSTORE_TARGETS` | Bazel targets | What the bundle holds: the `zarr3` driver with its codecs, the `file` key-value store, and the parts of the C++ API that need no other dependency. |
| `PRAENORA_DEPS_RIEGELI_TARGETS` | Bazel targets | The parts of riegeli that these use. |
| `FETCHCONTENT_FULLY_DISCONNECTED` | `ON` | A download is an error. |
| `TENSORSTORE_USE_SYSTEM_NLOHMANN_JSON` | `ON` | The API uses nlohmann/json, so consumers must have the nlohmann/json that TensorStore was compiled against; it is the bundle's. |
| `TENSORSTORE_USE_SYSTEM_JPEG`, `TENSORSTORE_USE_SYSTEM_DAV1D` | `ON` | The bundle uses neither library, but without these options the generated files require the assembler NASM. |
| `CMAKE_CXX_FLAGS_DEBUG` (MSVC only) | CMake's default with `/RTCs` in place of `/RTC1` | `/RTC1` also contains `/RTCu`, which stops the program when it reads a variable to which nothing was assigned. TensorStore does this where the value does not matter, for example when it reads an array converted to another data type ([Platform notes](#platform-notes)). This applies to the C++ code of TensorStore and of the dependencies built with it; their C code keeps `/RTC1`. |

**The sources of the dependencies.** The generated files expect the sources of each dependency in
the build tree, with a `CMakeLists.txt` and a `BUILD.bazel` that TensorStore supplies. The build
makes a directory `work/tensorstore/build/_deps/<name>-src` for each, which holds links to the files
of the submodule and these generated files. The links are symbolic; on Windows, where symbolic
links need a privilege, they are hard links, so there the build tree must be on the same volume as
the submodules (not yet verified). When the commit of one of these submodules changes, the next
build makes the links again.

**`half`** is the type of `float16` in TensorStore's API (`tensorstore/data_type.h`), so the bundle
cannot leave it out. It has no Git repository of its author, who publishes archives and a Subversion
repository on SourceForge. The submodule `external/half` is
[anydsl/half](https://github.com/anydsl/half), a mirror of the Subversion repository that others
maintain. At the pinned commit ("Release 2.2.1"), `include/half.hpp`, the one file that the build
uses, and `LICENSE.txt` are identical to those in `half-2.2.1.zip`, the archive that TensorStore
names in `third_party/net_sourceforge_half/workspace.bzl` with its SHA-256. The SHA-256 of
`half.hpp` is `5281407bbe54a04e042b1ecbb6e454cd950b9f55cb8c832eb4be5e053710d43f`. This submodule is
the one exception to the rule that a submodule names an upstream commit. Move it only to a commit at
which both files are identical to those in the archive that TensorStore then names, and update the
SHA-256 here.

**zlib** is Chromium's copy, which TensorStore names. libroadrunner-deps has another zlib; the two
are in different libraries of the bundle ([outputs.md](outputs.md#tensorstore)).

`git submodule update --recursive` also fetches the submodules of snappy (GoogleTest and
Benchmark). The build makes no links to the files of a dependency's own submodules, which the
archives that TensorStore names do not hold either. TensorStore's generator reads every Bazel file
of a dependency and would stop at those of GoogleTest: they name Abseil's repository
`com_google_absl`, and TensorStore names it `abseil-cpp`.

## Checking a bundle

`ctest --preset <preset>` runs two tests on the bundle in `CMAKE_INSTALL_PREFIX`:

- `bundle.manifest` checks that the manifest names this build's version, platform, compiler and
  build type, that the directories it lists for consumers exist, with `json-schema-validator`
  first, that the files the Praenora runtime's finders look for exist, under their names on each
  platform ([outputs.md](outputs.md#windows-library-names)), that it lists license files for this
  repository and for every component and that they exist, that it names `tensorstore` as the
  directory of each of TensorStore's dependencies, and that no CMake file of the bundle names a
  path in the build tree. It also fails when the bundle has a file of Python, a CMake file that
  finds Python, or a library or program that uses functions of CPython. One file with `python` in
  its name is allowed, which libRoadRunner installs on Windows and nothing uses: the script of an
  Inno Setup installer, `libRoadRunner-python-2.7-win32-full-setup.iss`.
- `bundle.consumer` configures and builds [`tests/consumer`](../tests/consumer), a project that
  finds the bundle through `find_package(PraenoraRuntimeDeps)` with the bundle as its only prefix,
  finds json-schema-validator, nlohmann/json, jsoncons, Eigen and TensorStore (and checks that they
  come from the bundle; the last three at exactly the bundle's version, as the Praenora runtime
  requests jsoncons), libRoadRunner and libAntimony as the runtime does, and links them, without
  TensorStore, into one program.
  Before libSBML's package, it sets `EXPAT_LIBRARY` and `EXPAT_INCLUDE_DIR` from expat's package,
  as libRoadRunner's and libAntimony's builds do
  ([outputs.md](outputs.md#windows-library-names)). On Windows, it compiles the program with
  `LIBSBML_STATIC`, `LIBLAX_STATIC` and `LIB_EXPORTS`, without which libSBML's and libAntimony's
  headers declare their functions for import from a DLL
  ([outputs.md](outputs.md#windows-compile-definitions)).
  The program compares the versions the libraries report with the bundle's, converts an Antimony
  model to SBML and simulates it with libRoadRunner against the exact solution, and validates a
  valid and an invalid document against a JSON Schema with json-schema-validator, and against a
  JSON Schema 2020-12 with jsoncons, and computes the eigenvalues of a covariance matrix with
  Eigen. The project also checks that the bundle's version file
  refuses a newer version, another operating system, another architecture and, on macOS, an
  older deployment target.

  A second program loads a shared library that links TensorStore, as the runtime's service
  providers link their engines, compiled with the runtime's language settings and with an export
  list. In a new directory, it writes and reads a zarr v3 array with each codec of the `zarr3`
  driver and each compressor of `blosc`, writes and reads parts of an array, and reads it converted
  to another data type and with its format detected. It checks that writes in an isolated
  transaction are on disk after the commit only, and not at all when the transaction is aborted or
  dropped; that an array bound to a transaction cannot leave it before it ends, and refuses writes
  after; and that a missing array, a driver outside the bundle, a write to an array opened for
  reading and an atomic transaction that writes to an array are refused with an error. It also
  computes with Eigen on an array that it read, and on its transpose, without a copy. On Linux and
  macOS, a third program does the same with assertions compiled in (without `NDEBUG`), as in a
  Debug build of the runtime.

  In a Debug build on Windows, a failed assertion of the C or C++ runtime library, a failed check of
  its debug heap or of `/RTC1`, and `abort()` show a dialog by default, and the program waits for an
  answer. Once `main` has started, the programs of the test print the message and end instead
  ([`unattended.cpp`](../tests/consumer/unattended.cpp); verified for a failed check of `/RTC1`). So
  that this includes the initialization of the DLL that links TensorStore, the second program loads
  it only when it calls it (`/DELAYLOAD`).

CTest ends a test that takes longer than 15 minutes, and then prints the test's output, whose last
step is the one that did not end.

The final check is a build of the Praenora runtime with its `roadrunner` and `antimony`
providers against the bundle, and its tests ([outputs.md](outputs.md#consuming-a-bundle)).

## Updating an upstream dependency

The submodule commit, the pin in
[`cmake/PraenoraDepsVersions.cmake`](../cmake/PraenoraDepsVersions.cmake) and the bundle's version
change together. For example, for a new libRoadRunner tag `v2.11.1`:

1. Check out the tag in the submodule:

   ```sh
   git -C external/roadrunner fetch --depth 1 origin tag v2.11.1
   git -C external/roadrunner checkout v2.11.1
   ```

   For libroadrunner-deps, then also run
   `git -C external/libroadrunner-deps submodule update --init --recursive --depth 1`.
2. Use the versions upstream uses together: libRoadRunner's release workflow
   (`.github/workflows/main.yml` in its repository) names the libroadrunner-deps and llvm-13.x
   releases it builds against (`libroadrunner_deps_release_version`, `llvm_release_version`).
   For json-schema-validator, nlohmann/json and jsoncons, use the commits that the Praenora
   runtime pins for its fetched dependencies (`cmake/PraenoraDependencies.cmake` in its
   repository).
   When a release's tag does not compile with a supported compiler and the upstream branch of
   that release holds the fix, pin the branch's commit and record the name that
   `git describe --tags` gives it as its tag, as for LLVM (`v13.1-6-g4cb21e5280cb` on
   `release/13.x`). Fetch such a commit by its hash:
   `git -C external/llvm fetch --depth 1 origin <commit>`.
   For TensorStore, move its dependencies too. TensorStore names their versions in
   `third_party/<directory>/workspace.bzl`; `PRAENORA_DEPS_TENSORSTORE_PINS` in
   `cmake/PraenoraDepsVersions.cmake` names the directory of each, and configuration stops when a
   version there is not the one that TensorStore names. nlohmann/json is among them: a TensorStore
   release that names another version than the Praenora runtime pins needs a decision first. When
   the API has a new library, add its target to `PRAENORA_DEPS_TENSORSTORE_TARGETS`; the headers in
   the directories of the public API are installed whether or not their library is built.
   For Eigen, use the tag of a release. A header can state the license of code that it includes;
   the list of its license files names those whose terms no `COPYING` file holds.
3. Update the repository, tag and version of each changed component in
   `cmake/PraenoraDepsVersions.cmake`, and raise the bundle's version in `CMakeLists.txt`
   ([outputs.md](outputs.md#versions)). Check the component's license files: the list
   `PRAENORA_DEPS_<component>_LICENSES` names them, the build stops when one of them is missing,
   and a new or changed license goes into the table in
   [outputs.md](outputs.md#licenses). A text that the submodule does not hold goes into
   `licenses/<component>/`, unchanged and from its owner, and into
   `PRAENORA_DEPS_<component>_LICENSE_TEXTS`. When the build stops because an object file path is longer
   than `PRAENORA_DEPS_LONGEST_OBJECT_PATH`, set it to the length the message names and update
   the lengths in [Platform notes](#platform-notes) and in the workflow's comment.
4. Build and check the bundle, then build and test the Praenora runtime against it. The runtime
   accepts libRoadRunner 2.11.x, LLVM 13 and libAntimony 3.3.x only, and the runtime that
   validates with jsoncons requires the jsoncons version it pins, exactly; another release needs a
   change in the runtime first. The runtime does not use TensorStore or Eigen yet.
5. Update the tables in [README.md](../README.md) and the versions named in these documents, then
   stage the submodule and the files together:
   `git add external/roadrunner cmake/PraenoraDepsVersions.cmake CMakeLists.txt README.md docs`.

Never commit changes inside a submodule's working tree: the bundle is built from upstream commits
only (for `half`, a mirror's, [TensorStore](#tensorstore)), and the manifest marks a component whose
working tree differs from its recorded commit (`modified`).

## Platform notes

- **TensorStore** is verified with `linux-x64-release` (GCC 13 on Ubuntu 24.04), built locally and
  on GitHub Actions, and with `macos-arm64-release` and `windows-x64-release` on GitHub Actions.
  `windows-x64-debug` builds there, but `bundle.consumer` has not passed yet: `/RTC1` stopped it
  when it read an array converted to another data type, because TensorStore copies an array of which
  it assigned no element (`buffer_kinds` in `tensorstore/internal/nditerable_buffer_management.h`).
  The copied values are not used. The C++ code of TensorStore's build is now compiled without the
  part of `/RTC1` that reports this ([TensorStore](#tensorstore)), but the checks that follow in
  `bundle.consumer` are not yet verified with `windows-x64-debug`. The header is not part of the
  bundle, so code that a consumer compiles does not contain this copy. `bundle.consumer` compiles
  its programs with `/RTC1`.
- **Symbolic links.** On Linux and macOS, the paths of the checkout and of the build tree must not
  contain a symbolic link, because the generator of TensorStore's build files fails with one.
  Configuration then stops and names the real path; run the commands there (`cd "$(pwd -P)"`).
- **macOS.** The bundle needs macOS 14.0 or later by default (`CMAKE_OSX_DEPLOYMENT_TARGET`); the
  Praenora runtime must be configured with the same deployment target or a newer one, or its linker
  warns about every library of the bundle. Building for an older target is not verified.
- **Linux.** Verified with `linux-x64-release` and GCC 13 on Ubuntu 24.04 (GitHub Actions);
  `linux-x64-debug` is not yet verified. The bundle uses `lib`, never `lib64`, so its layout is
  the same on every distribution. The manifest names the distribution the bundle was built on
  (`platform.distribution`); a bundle runs on that distribution's C library version or a newer one.
- **Windows.** The bundle without TensorStore is verified with both presets and Visual Studio 2022
  (toolset 143) on GitHub Actions. Run the presets from a Visual Studio 2022 developer command
  prompt for x64, which provides `cl` and Ninja. The bundle uses the shared C runtime library
  (`/MD`, or `/MDd` for Debug), as the Praenora runtime requires; libRoadRunner installs a `cmake`
  directory there that the manifest lists for consumers. `cl` stops with error C1083 when the path
  of an object file is longer than 259 characters, and the upstream builds write object files up to
  186 characters below the work directory `build/<preset>/work`
  (`PRAENORA_DEPS_LONGEST_OBJECT_PATH` in
  [`cmake/PraenoraDepsVersions.cmake`](../cmake/PraenoraDepsVersions.cmake); the longest is a
  SUNDIALS object file in libroadrunner-deps). The path of the checkout must therefore be at most
  41 characters long, such as `C:\src\praenora-runtime-deps`; configuration stops with a message
  when the build tree's path is too long. For a checkout with a longer path, map a drive letter
  to its parent directory, for example `subst P: C:\Users\<user>\source\repos`, and run every
  command of the presets in `P:\praenora-runtime-deps`, as the workflow does
  ([releasing.md](releasing.md#the-workflow)). The build tree records the path it was configured
  from, so do not mix the two paths.
  For TensorStore, according to its build files (not yet verified): its zlib is compiled for
  processors with AVX, and the static libraries of `windows-x64-debug` hold their debugging
  information (`/Z7`), which makes them larger.
