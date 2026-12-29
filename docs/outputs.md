# Outputs

A build produces a bundle: a directory that holds the installations of LLVM, libRoadRunner (with
libroadrunner-deps), libAntimony, json-schema-validator (with nlohmann/json), jsoncons, Eigen and
TensorStore, their license files, a manifest and a CMake package. The `package` target archives it,
and releases of this repository publish the archives ([releasing.md](releasing.md)). This document
describes the bundle, its name and version, how the
[Praenora runtime](https://github.com/INFLECT-Praenora/praenora-runtime) consumes it, and the
licenses of what it holds.

## Layout

```
<bundle>/
  praenora-runtime-deps.json        manifest
  lib/cmake/PraenoraRuntimeDeps/    CMake package: version and platform check, variables
  llvm/                             LLVM 13.0.1: bin/llvm-config, include/, lib/ (static libraries),
                                    lib/cmake/llvm/
  roadrunner/                       libRoadRunner 2.11.0 and a copy of libroadrunner-deps:
                                    include/ (rr/, sbml/, sbmlnetwork/, Poco/, ...),
                                    lib/ (roadrunner-static and the static libraries it links,
                                    and libRoadRunner's shared libraries),
                                    lib/cmake/ (CMake packages; POCO's in lib/cmake/Poco/)
  antimony/                         libAntimony 3.3.0: include/antimony_api.h,
                                    lib/libantimony-static.a, a shared library and
                                    command-line tools in bin/
  json-schema-validator/            json-schema-validator 2.4.1:
                                    include/nlohmann/json-schema.hpp,
                                    lib/libnlohmann_json_schema_validator.a (static),
                                    lib/cmake/nlohmann_json_schema_validator/;
                                    and the nlohmann/json 3.12.0 it is compiled against:
                                    include/nlohmann/, share/cmake/nlohmann_json/
  jsoncons/                         jsoncons 1.10.0, header-only: include/jsoncons/,
                                    include/jsoncons_ext/, share/cmake/jsoncons/
  eigen/                            Eigen 5.0.1, header-only: include/eigen3/ (Eigen/ and
                                    unsupported/Eigen/), share/eigen3/cmake/
  tensorstore/                      TensorStore 0.1.87 with the zarr3 driver:
                                    include/ (tensorstore/, and absl/, riegeli/ and half.hpp,
                                    which its headers include), lib/libtensorstore.a,
                                    lib/libtensorstore_drivers.a, lib/cmake/tensorstore/
  licenses/                         license files: this repository's in praenora-runtime-deps/,
                                    each component's in <component>/ under its path in the
                                    upstream sources ([Licenses](#licenses))
```

The installation directories correspond to the prefixes that the Praenora runtime's
documentation calls `<LLVM>`, `<RR>`, `<ANT>`, `<json-schema-validator prefix>` and
`<jsoncons prefix>`; the runtime does not use `eigen/` or `tensorstore/` yet. The file names
are those of Linux and macOS; on Windows, several libraries have other names
([Windows library names](#windows-library-names)).

nlohmann/json names its version in the symbols of every function that takes its types, such as
json-schema-validator's and TensorStore's, so a consumer of either must compile against the same
nlohmann/json version. The bundle therefore holds both, and a consumer must find the bundle's
nlohmann/json before any other ([Consuming a bundle](#consuming-a-bundle)).

jsoncons is the JSON Schema validator (draft-07 and 2020-12) that replaces json-schema-validator in
the Praenora runtime. The bundle holds both, so that versions of the runtime from before and after
the change build against it. jsoncons does not use nlohmann/json.

TensorStore reads and writes zarr v3 arrays on local file systems, for a service of the Praenora
runtime ([TensorStore](#tensorstore)).

Eigen computes with matrices in C++: products, decompositions, solvers and reductions. It can use
an array that TensorStore read without copying it ([Eigen](#eigen)).

The bundle neither holds nor needs Python, which is a tool of the build only: it has no
interpreter, module or extension, and none of its libraries and programs uses CPython. The test
`bundle.manifest` checks this. The Praenora runtime's Python environment is the bundle of another
repository, [praenora-runtime-pyenv](https://github.com/INFLECT-Praenora/praenora-runtime-pyenv).
Some of LLVM's CMake files, such as `AddLLVM.cmake`, define functions that run Python, for projects
that extend LLVM's own build; LLVM's package (`LLVMConfig.cmake`) does not load them.

## Names

A bundle's name identifies its version, platform, compiler and build type:

```
praenora-runtime-deps-<version>-<os>-<arch>-<compiler>-<config>
```

for example `praenora-runtime-deps-0.3.0-macos-arm64-appleclang17-release`. No field contains `-`.

| Field | Values | Source |
|---|---|---|
| `version` | `MAJOR.MINOR.PATCH` ([Versions](#versions)) | `project(VERSION)` in `CMakeLists.txt` |
| `os` | `linux`, `macos`, `windows` | the target system |
| `arch` | `x86_64`, `arm64` | `CMAKE_OSX_ARCHITECTURES` on macOS, the compiler's target elsewhere |
| `compiler` | `appleclang<major>`, `clang<major>`, `gcc<major>`, `msvc<toolset>` | the C++ compiler; for MSVC its toolset, such as `msvc143` for Visual Studio 2022 |
| `config` | `release`, `debug` | `CMAKE_BUILD_TYPE` |

The operating system and architecture names are the Praenora runtime's. The archive is
`<name>.tar.xz` on Linux and macOS and `<name>.zip` on Windows, written to
`build/<preset>/package/`; it unpacks into a directory `<name>/`. Beside it, `<name>.tar.xz.sha256`
(or `.zip.sha256`) holds its SHA-256 checksum in the format of `sha256sum`. A release publishes
both files under these names ([From a release](#from-a-release)).

Labels that do not appear in the name are in the manifest and the CMake package: the macOS
deployment target, the Linux distribution, the compiler's full version, the C++ standard library
and the MSVC runtime library.

## Versions

The bundle's version follows semantic versioning and is independent of the upstream versions,
which the manifest records. It is `project(VERSION)` in `CMakeLists.txt`.

- **Minor version** (while the major version is 0), or **major version** (from 1.0): raised by
  every change to what a consumer links or finds: an upstream commit, an upstream build option, a
  default such as the macOS deployment target, the compiler that builds a published bundle, the
  layout of the installation directories, or a manifest format version.
- **Patch version**: raised by changes that leave the libraries and the installation directories
  as they were, such as a new manifest field, a change to the license files, a fix to the CMake
  package, or documentation.

A published release is never replaced ([releasing.md](releasing.md)), so a bundle that must be
built again for a published version gets a new version.

Bundles of one version built on other platforms or with other compilers differ in their names. Two
builds of one commit of this repository have the same version; the manifest's `source.commit`
identifies the commit.

The CMake package accepts a requested version when the bundle's version is at least that version
and, while the major version is 0, has the same minor version (from 1.0, the same major version).
A consumer therefore requests `MAJOR.MINOR`, for example `find_package(PraenoraRuntimeDeps 0.3)`.

## Manifest

`praenora-runtime-deps.json` is one JSON object. Paths are relative to the bundle directory. A
value that could not be determined is `null`.

| Member | Meaning |
|---|---|
| `manifest_version` | Format version of the manifest, `1`. Raised when a member is removed or changes meaning. |
| `name`, `version`, `package` | `praenora-runtime-deps`, the bundle's version and its name ([Names](#names)). |
| `source.repository`, `source.commit`, `source.modified` | This repository, the commit the bundle was built from, and whether the working tree had uncommitted changes to tracked files. |
| `source.licenses` | This repository's license file in the bundle, `licenses/praenora-runtime-deps/LICENSE`, as an array. |
| `platform.os`, `platform.arch` | The `os` and `arch` labels. |
| `platform.os_min_version` | macOS: the deployment target (`CMAKE_OSX_DEPLOYMENT_TARGET`). |
| `platform.distribution` | Linux: the distribution and its version, from `/etc/os-release`, such as `ubuntu-24.04`. |
| `compiler.id`, `compiler.version`, `compiler.label` | CMake's compiler identifier and version, and the `compiler` label. |
| `compiler.cxx_stdlib` | `libc++`, `libstdc++` or `msvc-stl`. |
| `compiler.msvc_runtime` | Windows: `MultiThreadedDLL` (`/MD`) or `MultiThreadedDebugDLL` (`/MDd`). |
| `build_type` | `Release` or `Debug`. |
| `components.<name>` | For `llvm`, `libroadrunner-deps`, `roadrunner`, `antimony`, `nlohmann-json`, `json-schema-validator`, `jsoncons`, `eigen`, `tensorstore` and the libraries inside TensorStore's (`abseil-cpp`, `c-blosc`, `half`, `lz4`, `re2`, `riegeli`, `snappy`, `zlib`, `zstd`): `version` (as the installed files report it; `null` for libroadrunner-deps, which states none, and for the libraries inside TensorStore's), `repository`, `ref` (the upstream tag; for a commit after a tag, the name that `git describe --tags` gives it, such as `v13.1-6-g4cb21e5280cb`; for a commit that no tag leads to, the commit), `commit` (the submodule's commit), `modified` (whether the submodule differs from the commit this repository records, or has changes in its working tree), `prefix` (the directory that holds it) and `licenses` (its license files in the bundle, [Licenses](#licenses)). `components.llvm.targets` lists LLVM's targets. |
| `libraries` | Versions of libraries inside libroadrunner-deps: `libsbml`, `sundials`, `poco`, `expat`, `zlib`, `sbmlnetwork`. |
| `consumer.cmake_prefix_path` | The directories a consumer adds to `CMAKE_PREFIX_PATH`, in this order; `json-schema-validator` is first. |
| `consumer.llvm_install_prefix` | The directory a consumer passes as `LLVM_INSTALL_PREFIX`. |

## CMake package

`lib/cmake/PraenoraRuntimeDeps` holds a package that defines variables and no targets. It is found
with the bundle directory on `CMAKE_PREFIX_PATH`, or with `PraenoraRuntimeDeps_DIR` set to that
directory.

`PraenoraRuntimeDepsConfigVersion.cmake` checks the request ([Versions](#versions)) and refuses the
bundle, whatever the requested version, when the consuming project targets another operating
system or architecture, a macOS deployment target older than the bundle's, or, with MSVC, an older
toolset than the one that built the bundle. `find_package` then reports the bundle as not
accepted, with the reasons after its version.

`PraenoraRuntimeDepsConfig.cmake` sets, besides `PraenoraRuntimeDeps_VERSION`:

| Variable | Value |
|---|---|
| `PraenoraRuntimeDeps_ROOT` | The bundle directory. |
| `PraenoraRuntimeDeps_MANIFEST` | The manifest's path. |
| `PraenoraRuntimeDeps_PACKAGE_NAME` | The bundle's name. |
| `PraenoraRuntimeDeps_OS`, `_ARCH`, `_OS_MIN_VERSION`, `_COMPILER_ID`, `_COMPILER_VERSION`, `_COMPILER_LABEL`, `_CXX_STDLIB`, `_MSVC_RUNTIME`, `_BUILD_TYPE` | The labels, as in the manifest. |
| `PraenoraRuntimeDeps_LLVM_VERSION`, `_LLVM_TARGETS`, `_ROADRUNNER_VERSION`, `_ANTIMONY_VERSION`, `_LIBSBML_VERSION`, `_SUNDIALS_VERSION`, `_SBMLNETWORK_VERSION`, `_JSON_SCHEMA_VALIDATOR_VERSION`, `_NLOHMANN_JSON_VERSION`, `_JSONCONS_VERSION`, `_EIGEN_VERSION`, `_TENSORSTORE_VERSION` | Versions of what the bundle holds. |
| `PraenoraRuntimeDeps_PREFIX_PATH` | The absolute directories for `CMAKE_PREFIX_PATH`, in the order of `consumer.cmake_prefix_path`. |
| `PraenoraRuntimeDeps_LLVM_INSTALL_PREFIX`, `_ROADRUNNER_PREFIX`, `_ANTIMONY_PREFIX`, `_JSON_SCHEMA_VALIDATOR_PREFIX`, `_JSONCONS_PREFIX`, `_EIGEN_PREFIX`, `_TENSORSTORE_PREFIX` | The installation directories. |

## Consuming a bundle

### The Praenora runtime's local presets

The Praenora runtime finds nlohmann/json and its JSON Schema validator, jsoncons
(json-schema-validator in versions from before the change to jsoncons), which every build of it
needs, and libRoadRunner, LLVM and libAntimony, which its providers need, through
`CMAKE_PREFIX_PATH` and `LLVM_INSTALL_PREFIX` (see `docs/platforms.md` and
`docs/developer-guide.md` in the runtime's repository). Its other dependencies (yaml-cpp, spdlog,
GoogleTest) are not in the bundle and still come from Homebrew or the distribution's packages.

With `<bundle>` the bundle directory, such as `install/macos-arm64-release` of a clone of this
repository, the hidden presets in the runtime's `CMakeUserPresets.json` list the bundle's
directories as follows; their other cache variables stay as the runtime's documentation gives
them. `<bundle>/json-schema-validator` comes before `/opt/homebrew`, which holds an nlohmann/json
of its own, so that the runtime compiles against the nlohmann/json that json-schema-validator was
compiled against ([Layout](#layout)). `<bundle>/jsoncons` follows it; a runtime that validates
with json-schema-validator does not look for jsoncons, and one that validates with jsoncons asks
for exactly the version it pins.

```json
{
  "name": "dev-local",
  "hidden": true,
  "cacheVariables": {
    "CMAKE_PREFIX_PATH": "<bundle>/json-schema-validator;<bundle>/jsoncons;/opt/homebrew"
  }
},
{
  "name": "dev-engines-local",
  "hidden": true,
  "cacheVariables": {
    "CMAKE_PREFIX_PATH": "<bundle>/json-schema-validator;<bundle>/jsoncons;/opt/homebrew;<bundle>/roadrunner;<bundle>/roadrunner/lib/cmake;<bundle>/roadrunner/lib/cmake/Poco;<bundle>/llvm;<bundle>/antimony",
    "LLVM_INSTALL_PREFIX": "<bundle>/llvm",
    "PRAENORA_WITH_ROADRUNNER": "ON",
    "PRAENORA_WITH_ANTIMONY": "ON"
  }
}
```

The presets for one provider take the corresponding subset after
`<bundle>/json-schema-validator;<bundle>/jsoncons;/opt/homebrew`: for `dev-roadrunner-local`, the
`roadrunner` directories, `llvm` and `LLVM_INSTALL_PREFIX`; for `dev-antimony-local`,
`<bundle>/roadrunner`, `<bundle>/roadrunner/lib/cmake` and `<bundle>/antimony`. A runtime that uses
TensorStore needs `<bundle>/tensorstore` too, and one that uses Eigen `<bundle>/eigen`, in these
presets and in those of its workflow, which list the directories themselves and do not read
`consumer.cmake_prefix_path`. On macOS, the runtime's `CMAKE_OSX_DEPLOYMENT_TARGET` must be at least
the bundle's (`platform.os_min_version`, 14.0 by default).

jsoncons is header-only, so the runtime compiles it with its own flags, and its sanitizer builds can
use the bundle's jsoncons (not yet verified). In versions of the runtime that validate with
json-schema-validator, the sanitizer builds compile that library from its sources instead
(`PRAENORA_FETCH_JSON_SCHEMA_VALIDATOR`). The submodule `external/json-schema-validator` of a clone
of this repository is a copy of the commit that these versions pin, which
`FETCHCONTENT_SOURCE_DIR_NLOHMANN_JSON_SCHEMA_VALIDATOR` can name (not yet verified).

### From a release

The release `v<version>` of this repository holds the archive of each bundle of that version and
its `.sha256` file ([releasing.md](releasing.md)), at
`https://github.com/INFLECT-Praenora/praenora-runtime-deps/releases/download/v<version>/<file>`.
Published releases do not change. A consumer pins the version and, for each platform, the
archive's name and SHA-256, and checks the archive against the pinned SHA-256 after downloading
it; the `.sha256` file beside the archive only detects a damaged download. Raising the pin is a
change of the consumer, reviewed like any other.

A job of the Praenora runtime on GitHub Actions uses the bundle built on its own runner image
(the runner labels are in [releasing.md](releasing.md#the-workflow)): the runtime must build with
the compiler that built the bundle, or a newer one of the same family. The runtime's workflow
downloads and checks the archives with `cmake/praenora_fetch_runtime_deps.cmake`, which reads the
pin in `cmake/PraenoraRuntimeDepsPin.cmake` (both in its repository). A job can also fetch an
archive with a step such as this one for Linux (not yet verified):

```yaml
- name: Fetch the dependency bundle
  env:
    GH_TOKEN: ${{ github.token }}
    DEPS_VERSION: 0.3.0
    DEPS_ARCHIVE: praenora-runtime-deps-0.3.0-linux-x86_64-gcc13-release.tar.xz
    DEPS_SHA256: <the archive's SHA-256>
  run: |
    gh release download "v$DEPS_VERSION" --repo INFLECT-Praenora/praenora-runtime-deps \
        --pattern "$DEPS_ARCHIVE" --dir "$RUNNER_TEMP"
    cd "$RUNNER_TEMP"
    echo "$DEPS_SHA256  $DEPS_ARCHIVE" | shasum -a 256 -c
    tar -xf "$DEPS_ARCHIVE"
    echo "PRAENORA_RUNTIME_DEPS=$RUNNER_TEMP/${DEPS_ARCHIVE%.tar.xz}" >> "$GITHUB_ENV"
```

This repository is public, so the download needs no secret, and it works in jobs for pull
requests from forks. On Windows the archive is a `.zip`. A hidden configure preset of the runtime
then lists the bundle's directories as in
[The Praenora runtime's local presets](#the-praenora-runtimes-local-presets), with
`$env{PRAENORA_RUNTIME_DEPS}` in place of `<bundle>`; on Windows, `roadrunner/cmake` is among
them (`consumer.cmake_prefix_path` lists the directories of each platform). The runtime's other
dependencies come from the runner's package manager. A developer can download an archive the same
way, for example
`gh release download v0.3.0 --repo INFLECT-Praenora/praenora-runtime-deps --pattern '*-macos-arm64-*'`,
instead of building the bundle.

### Checking a bundle at build time

A consumer's build can check a bundle's version and labels before it uses the bundle:

```cmake
# CMAKE_PREFIX_PATH holds <bundle>, or PraenoraRuntimeDeps_DIR names
# <bundle>/lib/cmake/PraenoraRuntimeDeps.
find_package(PraenoraRuntimeDeps 0.3 CONFIG REQUIRED)
list(PREPEND CMAKE_PREFIX_PATH ${PraenoraRuntimeDeps_PREFIX_PATH})
set(LLVM_INSTALL_PREFIX "${PraenoraRuntimeDeps_LLVM_INSTALL_PREFIX}")
```

`find_package` stops the configuration when the bundle has another minor version or was built for
another platform ([CMake package](#cmake-package)). The other variables, such as
`PraenoraRuntimeDeps_COMPILER_LABEL` and `PraenoraRuntimeDeps_ROADRUNNER_VERSION`, are there for
further checks. The current Praenora runtime does not call `find_package(PraenoraRuntimeDeps)`; it
checks the versions of libRoadRunner, LLVM and libAntimony itself.

### TensorStore

[TensorStore](https://google.github.io/tensorstore/) is a C++ library that reads and writes
multidimensional arrays. The bundle holds its `zarr3` driver, with the codecs `blosc`, `bytes`,
`crc32c`, `gzip`, `sharding_indexed`, `transpose` and `zstd`, and its `file` key-value store. The
drivers `auto`, which detects the format of an existing array, and `cast`, `downsample` and
`stack`, which present other arrays, are there too. It does not hold other drivers (such as `zarr`,
for zarr v2) or key-value stores (such as `memory`, `s3` and `gcs`): opening an array with one of
them returns an error.

```cmake
find_package(tensorstore 0.1.87 EXACT CONFIG REQUIRED)
target_link_libraries(<target> PRIVATE tensorstore::all_drivers)
```

The CMake package is written by this repository; TensorStore has none. It accepts a request for
its own version only, because TensorStore's 0.x versions promise no compatibility with each other.
TensorStore's sources state no version: the package and the manifest report the tag of the pinned
commit, and `components.tensorstore.commit` identifies the sources.

- **Targets.** Link `tensorstore::all_drivers`. The drivers, codecs and context resources register
  themselves in static initializers, which the target links whole. `tensorstore::tensorstore` is
  the library without them: a program that links only this target builds, but opening an array
  fails. The names are those of TensorStore's own CMake build. The package needs CMake 3.24.
- **C++20.** The headers need C++20, and the targets request it (`cxx_std_20`). The Praenora
  runtime compiles as C++17; CMake raises the standard for the targets that link TensorStore and
  leaves the others as they are.
- **nlohmann/json.** The API takes JSON values of nlohmann/json, so the package finds nlohmann/json
  and accepts version 3.12.0 only, the bundle's.
- **Headers.** The bundle holds the headers of the public API and those they include. The headers
  of Abseil and riegeli are there for this purpose: they are not complete installations, and the
  bundle has no CMake package for them. Headers that need libraries outside the bundle are left
  out (`tensorstore/serialization/protobuf.h` and `tensorstore/util/json_absl_flag.h`), as are
  those for tests.
- **Debug builds.** On Linux and macOS, a consumer that is compiled without `NDEBUG` can link the
  Release bundle (the check `bundle.consumer` does so), with two limits. Abseil's hash containers
  call a function without `NDEBUG` that a Release library does not define, so a consumer that uses
  `absl::flat_hash_map` or its relatives itself does not link. And some classes in TensorStore's
  internal namespaces, such as `internal::TransactionState::Node`, have another size, so code that
  derives from them, such as a driver or a key-value store of its own, must be compiled with
  `NDEBUG` as the bundle is: otherwise it compiles and links, but corrupts memory.
- **Other copies of the same libraries.** `libtensorstore` holds Abseil, zlib and the other
  dependencies under their usual symbol names, and libroadrunner-deps holds another zlib. Do not
  link TensorStore and libRoadRunner into one library or program. The Praenora runtime's providers
  are shared libraries that export one function each, so one provider does not see the other's
  copy. This needs an export list, as the runtime's build has (a version script on Linux,
  `-exported_symbol` on macOS). The compiler's visibility settings are not enough, because they do
  not apply to the code of the static libraries: without the list, a shared library that links
  TensorStore exports several thousand symbols, zlib's among them.
- **Other Abseil headers.** The bundle's Abseil headers are in `<bundle>/tensorstore/include`. A
  target that also links a library whose include directory holds another Abseil must list
  `tensorstore::all_drivers` first, because the compiler searches the include directories in the
  order in which the target links the libraries. This applies to Homebrew's libraries, such as
  spdlog, on a machine that has Homebrew's Abseil: they share `/opt/homebrew/include`. In the other
  order the target compiles against the other Abseil, and the link fails with undefined symbols that
  name its version, such as `absl::lts_20260817::Status`. Both orders were checked on macOS with
  Homebrew's spdlog; other platforms are not yet verified.
- **ThreadSanitizer.** A consumer that is compiled with `-fsanitize=thread` links the bundle, but
  ThreadSanitizer then reports data races in TensorStore's code. Compile the source files that
  include TensorStore's headers with `-fno-sanitize=thread`; the rest of the consumer can stay
  instrumented. On macOS, a provider built this way in a ThreadSanitizer build of the Praenora
  runtime ran without reports (other platforms are not yet verified). The reports in
  `tensorstore::internal_future` appear because the bundle's libraries are not instrumented: with an
  instrumented TensorStore they do not. An instrumented TensorStore does not help, however, because
  ThreadSanitizer then reports its thread pool. The pool's task queue
  (`tensorstore/internal/container/single_producer_queue.h`) uses `std::atomic_thread_fence`, which
  ThreadSanitizer does not support, so these reports are probably false (not yet verified).
- **Data types `r<N>`.** Creating an array with one of zarr v3's raw data types (`r8`, `r16` and so
  on) ends the process with a failed check (`range size mismatch`) instead of an error status. This
  is a defect of TensorStore 0.1.87; its published Python package does the same. A program that
  takes data types from elsewhere should refuse these.

**Transactions.** An array opened with a transaction, or combined with one
(`store | transaction`), collects its writes in memory until `transaction.CommitAsync()`:

- With the mode `isolated`, nothing is on disk before the commit, neither data nor the metadata of
  an array that is created, and nothing is written when the transaction is aborted or its last
  reference is dropped without a commit. Whoever holds the transaction therefore decides whether
  and when writes reach the disk.
- Once the transaction has ended, an array object that is bound to it refuses reads and writes.
- The commit of an `isolated` transaction is not atomic: it writes one file after another, and one
  that fails can leave some of them written.
- With the mode `atomic_isolated`, the `file` key-value store refuses a transaction that involves
  more than one file. Creating an array involves one; every write to an existing array involves
  more, because the array's metadata file is part of the transaction.

**What an array object allows.** An array object does not confine the code that has it, so a
program that decides when other code may write, such as a runtime for modules, cannot rely on a
transaction alone. Code that has an array object can

- open the array again from `store.spec()`, for writing and without the transaction, and then write
  directly, even while the transaction is open or when the array was opened for reading;
- commit its transaction (`store.transaction().CommitAsync()`);
- bind the object, after a commit, to another transaction or to none
  (`store | tensorstore::no_transaction`), and then write directly; and
- write any file of the array through its key-value store (`store.kvstore()`): directly when the
  array was opened for reading without a transaction, although the object itself then refuses
  writes, and otherwise as part of the array's transaction.

Such a program gives other code neither TensorStore's objects nor its transactions, but an
interface of its own that uses them.

By default, the `file` key-value store makes committed files durable with `fsync`
(`file_io_sync`), and uses lock files for concurrent writers.

### Eigen

[Eigen](https://gitlab.com/libeigen/eigen) is a C++ library for linear algebra: matrices and arrays,
products, reductions, decompositions, eigenvalues and solvers. It is header-only and needs no other
library.

```cmake
find_package(Eigen3 5.0 CONFIG REQUIRED)
target_link_libraries(<target> PRIVATE Eigen3::Eigen)
```

- **Version.** The package accepts a request for 5, 5.0 or 5.0.1. It refuses 3.4, the release series
  before 5.0. A project that supports both can request the range `3.4...5`, which accepts 3.4.1 and
  later. The package of Eigen 3.4.0 refuses every range that ends in another major version, this one
  too; request `3.4` for it.
- **C++14** or later is enough, so code that uses Eigen but not TensorStore can stay at C++17.
- **`unsupported/Eigen/`** holds further modules, for tensors and Fourier transforms among others.
  Eigen provides them without support.
- **Arrays of TensorStore.** An `Eigen::Map` with strides uses an array where it is. TensorStore's
  strides are in bytes and Eigen's in elements. The array must outlive the map:

  ```cpp
  tensorstore::SharedArray<const double, 2> array = ...;  // read from a store
  using Matrix = Eigen::Matrix<double, Eigen::Dynamic, Eigen::Dynamic, Eigen::RowMajor>;
  using Strides = Eigen::Stride<Eigen::Dynamic, Eigen::Dynamic>;
  constexpr Eigen::Index element = sizeof(double);
  const Eigen::Map<const Matrix, Eigen::Unaligned, Strides> matrix(
      array.data(), array.shape()[0], array.shape()[1],
      Strides(array.byte_strides()[0] / element, array.byte_strides()[1] / element));
  const Eigen::RowVectorXd mean = matrix.colwise().mean();
  ```

  The check `bundle.consumer` does this ([`matrix.cpp`](../tests/consumer/matrix.cpp)).
- **Compiler options.** The alignment of Eigen's types depends on the instruction set that the
  compiler targets, such as `-mavx`, and on `EIGEN_MAX_ALIGN_BYTES`. Code that passes these types to
  other code, within a program or across libraries, must be compiled with the same settings. An
  interface between libraries passes pointers, shapes and strides instead.
- **Fused multiply-add.** Where the compiler's target has these instructions, as arm64 has, Eigen
  uses them directly. `-ffp-contract=off`, with which the Praenora runtime's example modules are
  compiled, does not prevent this, so results can differ in the last digits between platforms.
- **Modules of the runtime.** The bundle is for the runtime's build. Modules are built against the
  runtime's module SDK, which does not contain Eigen, so the bundle alone does not give Eigen to
  them.

### Moving a bundle

A bundle can be moved, or unpacked anywhere, with one exception that the Praenora runtime handles:
libRoadRunner's package `roadrunner/lib/cmake/roadrunner-static-config.cmake` names LLVM's static
libraries by their absolute paths at the bundle's original location, as libRoadRunner's own release
binaries do with the paths of their build machine. The runtime's finder
(`cmake/PraenoraRoadrunner.cmake` in its repository) replaces each such path that does not exist
with the library of the same name in `LLVM_INSTALL_PREFIX/lib`. Another consumer needs the same
replacement. On a machine where the original location still exists, those paths keep naming the
libraries there.

The package files of libSBML, NuML and libSEDML (`roadrunner/lib/cmake/sbml-static-config.cmake`,
`libsbml-static-config.cmake` on Windows, and the two beside it) also append a directory of the
build machine to `CMAKE_MODULE_PATH`: the find modules of libroadrunner-deps' installation in the
build tree. Where that directory does not exist, the line has no effect and CMake's own `FindEXPAT`
module is used, as with libRoadRunner's release binaries.

### Windows library names

On Windows, static libraries end in `.lib`, and the upstream builds name some of them differently
from Linux and macOS. libroadrunner-deps adds the MSVC runtime library to the names of most of its
libraries: `md` for `/MD` (Release) and `mdd` for `/MDd` (Debug), such as `libsbml-staticmd.lib`
and `PocoFoundationmd.lib`. Their CMake packages name these files, so a consumer that finds them
by package needs nothing else. The libraries without a package, and expat, need care:

| Library | Linux and macOS | Windows, Release | Windows, Debug |
|---|---|---|---|
| libAntimony | `antimony/lib/libantimony-static.a` | `antimony/lib/libantimony-static.lib` | `antimony/lib/libantimony-static.lib` |
| SBMLNetwork | `roadrunner/lib/libsbmlnetwork-static.a` | `roadrunner/lib/libsbmlnetwork-staticmd.lib` | `roadrunner/lib/libsbmlnetwork-staticmdd.lib` |
| expat | `roadrunner/lib/libexpat.a` | `roadrunner/lib/libexpatMD.lib` | `roadrunner/lib/libexpatdMD.lib` |
| libSBML's package | `sbml-static` | `libsbml-static` | `libsbml-static` |

- **libAntimony.** `find_library(... NAMES antimony-static libantimony-static)` finds it with
  every CMake version. With MSVC, CMake 3.29 and later also try the prefix `lib`, so
  `antimony-static` alone finds it there; older versions do not.
- **SBMLNetwork.** `find_library(... NAMES sbmlnetwork-static libsbmlnetwork-static
  libsbmlnetwork-staticmd libsbmlnetwork-staticmdd)`, as libAntimony's own build does.
- **expat, for libSBML's package.** `libsbml-static-config.cmake` finds expat with a `FindEXPAT`
  module: libSBML's own while the build tree exists ([Moving a bundle](#moving-a-bundle)), and it
  searches the names `expat` and `libexpat` only. `find_package(libsbml-static CONFIG)` then stops
  with `Could NOT find EXPAT (missing: EXPAT_LIBRARY)`. As libRoadRunner's and libAntimony's builds
  do, a consumer sets `EXPAT_LIBRARY` and `EXPAT_INCLUDE_DIR` from expat's package first; the
  module then uses them:

  ```cmake
  find_package(expat CONFIG REQUIRED)
  get_target_property(EXPAT_LIBRARY expat::expat LOCATION)
  get_target_property(EXPAT_INCLUDE_DIR expat::expat INTERFACE_INCLUDE_DIRECTORIES)
  find_package(libsbml-static CONFIG REQUIRED)
  ```

The check `bundle.consumer` finds the bundle this way on every platform
([building.md](building.md#checking-a-bundle)), and passes on Windows for both presets.

### Windows compile definitions

On Windows, the headers of libSBML, libAntimony and SBMLNetwork declare their functions
`__declspec(dllimport)` unless the consumer defines otherwise. A call to such a function refers to
the symbol `__imp_<name>`, which only the import library of a DLL defines. Against the bundle's
static libraries, the link then fails with `LNK2019: unresolved external symbol __imp_<name>`, or
succeeds with warning `LNK4217` only where another library has already pulled in the object file
that defines the function. libRoadRunner's package sets `STATIC_RR` for its consumers; the packages
of libSBML and the two libraries without a package set nothing, so a consumer defines the
following for the code that includes their headers:

| Library | Definitions | Header that reads them |
|---|---|---|
| libSBML | `LIBSBML_STATIC`, `LIBLAX_STATIC` | `sbml/common/extern.h`, `sbml/xml/XMLExtern.h` |
| libAntimony | `LIB_EXPORTS` | `libutil.h` |
| SBMLNetwork | `LIBSBMLNETWORK_EXPORTS` | `sbmlnetwork/libsbmlnetwork_common.h` |

- **libSBML.** Its headers omit the attribute with these two definitions. libRoadRunner's build
  defines them too.
- **libAntimony.** `libutil.h` has no definition for a static library. With `LIB_EXPORTS` it
  declares the functions `__declspec(dllexport)`, and calls then refer to the names that
  `libantimony-static.lib` defines. libAntimony's build compiles its own programs, which link that
  library, this way. No other header of the bundle reads `LIB_EXPORTS`.
- **SBMLNetwork.** Its header follows libAntimony's pattern. `getLibraryVersion()`, the one
  function of SBMLNetwork that the check calls, is declared without the attribute, so the check
  does not define `LIBSBMLNETWORK_EXPORTS` (not yet verified for SBMLNetwork's other functions).

```cmake
if(WIN32)
    set_property(TARGET libsbml-static APPEND PROPERTY
        INTERFACE_COMPILE_DEFINITIONS LIBSBML_STATIC LIBLAX_STATIC)
    target_compile_definitions(<target> PRIVATE LIB_EXPORTS)
endif()
```

The check `bundle.consumer` compiles its program this way
([building.md](building.md#checking-a-bundle)), and passes on Windows for both presets. The
Praenora runtime's finders (`cmake/PraenoraRoadrunner.cmake` and `cmake/PraenoraAntimony.cmake`
in its repository) set these definitions too.

## Licenses

This repository's files are under the MIT license ([LICENSE](../LICENSE)): the build, the checks,
the documentation, and the manifest and CMake package that the build writes into a bundle. The
libraries in a bundle are not: each keeps the license of its upstream project. The bundle step
copies the license files of every component into `licenses/<component>/`, under their paths in the
upstream sources, and this repository's `LICENSE` into `licenses/praenora-runtime-deps/`; the
manifest lists them (`source.licenses`, `components.<name>.licenses`). A text that a component's
files refer to but its sources do not hold is in this repository's [`licenses`](../licenses)
directory, as its owner publishes it, and goes into the same directory of the bundle; this is so for
`LICENSE.chromium` only. The files are listed in
[`cmake/PraenoraDepsVersions.cmake`](../cmake/PraenoraDepsVersions.cmake), and the build stops
when one is missing.

| Component | License files (under `licenses/<component>/`) | License, as the files state it |
|---|---|---|
| LLVM | `llvm/LICENSE.TXT` | Apache License 2.0 with LLVM Exceptions |
| libRoadRunner | `LICENSE.txt`, `NOTICE.txt` | Apache License 2.0; `NOTICE.txt` names the software it uses |
| libSBML (libroadrunner-deps) | `third_party/libsbml/LICENSE.txt`, `third_party/libsbml/COPYING.txt` | LGPL 2.1 or later |
| libNUML (libroadrunner-deps) | `third_party/NuML/libnuml/LICENSE.txt` | LGPL 2.1 or later |
| libSEDML (libroadrunner-deps) | `third_party/libSEDML/LICENSE.txt` | BSD-style |
| SUNDIALS (libroadrunner-deps) | `third_party/sundials/LICENSE`, `third_party/sundials/NOTICE` | BSD 3-Clause |
| POCO (libroadrunner-deps) | `third_party/poco/LICENSE` | Boost Software License 1.0 |
| SBMLNetwork (libroadrunner-deps) | `third_party/SBMLNetwork/LICENSE` | MIT |
| CLAPACK (libroadrunner-deps) | `third_party/clapack/COPYING` | BSD-style (LAPACK) |
| expat (libroadrunner-deps) | `third_party/expat/COPYING` | MIT |
| zlib (libroadrunner-deps) | `third_party/zlib/LICENSE` | zlib |
| bzip2 (libroadrunner-deps) | `third_party/bzip2/LICENSE` | BSD-style |
| NLEQ1, NLEQ2 (libroadrunner-deps) | none | See below |
| rr-libstruct (libroadrunner-deps) | none | BSD-style, in its source files |
| libAntimony | `LICENSE.txt` | BSD 3-Clause |
| nlohmann/json | `LICENSE.MIT` | MIT |
| json-schema-validator | `LICENSE` | MIT |
| Eigen | `COPYING.README`, `COPYING.MPL2`, `COPYING.APACHE`, `COPYING.BSD`, `COPYING.MINPACK`, `Eigen/src/Core/arch/Default/Half.h`, `Eigen/src/Geometry/AlignedBox.h`, `Eigen/src/LU/arch/InverseSize4.h`, `Eigen/src/OrderingMethods/Eigen_Colamd.h`, `Eigen/src/SparseCore/SparseColEtree.h`, `Eigen/src/misc/lapacke.h`, `unsupported/Eigen/src/SpecialFunctions/SpecialFunctionsImpl.h` | MPL 2.0; some files: Apache License 2.0, BSD 3-Clause and the MINPACK license; the seven headers state the terms of code they include: BSD-style (`Half.h`, `AlignedBox.h`, `lapacke.h`) and other permissive terms (Intel's in `InverseSize4.h`, COLAMD's, SuperLU's, and the permission of the author of Cephes in `SpecialFunctionsImpl.h`) |
| TensorStore | `LICENSE`, `tensorstore/util/rational.h` | Apache License 2.0; `LICENSE` also holds the terms of code in TensorStore's files, MIT for the UTF-8 decoder in `tensorstore/internal/utf8.cc` among them; `rational.h` states the permissive terms of Boost.Rational, on which it is based |
| Abseil (`abseil-cpp`) | `LICENSE` | Apache License 2.0 |
| c-blosc | `LICENSE.txt`, `LICENSES/BITSHUFFLE.txt`, `LICENSES/FASTLZ.txt`, `LICENSES/STDINT.txt`, `LICENSES/ZLIB-NG.txt`, `blosc/win32/pthread.c` | BSD 3-Clause; code it includes: MIT (Bitshuffle, FastLZ, and `pthread.c`, which Windows uses), BSD-style (`stdint.h` for Windows) and zlib (zlib-ng) |
| half | `LICENSE.txt` | MIT |
| lz4 | `lib/LICENSE` | BSD 2-Clause (the library; its programs are not built) |
| re2 | `LICENSE`, `util/rune.cc` | BSD 3-Clause; `rune.cc` states a permissive license of Lucent Technologies |
| riegeli | `LICENSE` | Apache License 2.0 |
| snappy | `COPYING`, `snappy-c.h` | BSD 3-Clause; `snappy-c.h` states the same terms for another copyright holder |
| zlib (`zlib`, in TensorStore's libraries) | `LICENSE`, `LICENSE.chromium` | zlib; BSD 3-Clause for Chromium's additions, see below |
| zstd | `LICENSE`, `lib/dictBuilder/divsufsort.h` | BSD 3-Clause, chosen over the GPL 2.0 that upstream also offers; `divsufsort.h` states MIT for libdivsufsort |
| jsoncons | `LICENSE`, `include/jsoncons/nonstd/a5hash.hpp`, `include/jsoncons/utility/detail/grisu3.hpp`, `include/jsoncons_ext/bson/bson_decimal128.hpp`, `include/jsoncons_ext/bson/bson_oid.hpp` | Boost Software License 1.0; the four headers state the licenses of code they include: MIT (a5hash, Grisu3) and Apache License 2.0 (MongoDB's BSON code) |

The third column summarizes what the files say; no license review has been made. Points that
publishing bundles depends on:

- **NLEQ1 and NLEQ2.** libRoadRunner links both, so the bundle holds them as static libraries
  (`roadrunner/lib`, `nleq1-static` and `nleq2-static`). Their source files have no license file;
  they state the terms of the Zuse Institute Berlin (ZIB): use and modification for non-commercial
  purposes, no delivery of the code without ZIB's permission, and a license agreement with ZIB for
  commercial use. libRoadRunner's `NOTICE.txt` quotes these terms. Whether bundles that hold them
  may be published is open.
- **rr-libstruct** states a BSD license in its source files (`Wrappers/C/lsc_api.h`) and has no
  license file; the bundle does not hold that text.
- **libSBML and libNUML** are licensed under the LGPL 2.1 or later. Their sources are the commits
  that the manifest names. The Praenora runtime's providers link them statically.
- **Eigen** is under the MPL 2.0, and a program or library that is compiled with it contains code
  under this license. Section 3.2 of the MPL asks whoever distributes such a program to tell its
  recipients how to get the source code of these files. It is the commit that the manifest names,
  and the bundle holds its headers unchanged.
- **zlib in TensorStore's libraries** is Chromium's copy. Files that Chromium added, such as
  `adler32_simd.c`, state that they are under the BSD-style license in the `LICENSE` file of the
  Chromium source repository. That file is not in the zlib repository; `LICENSE.chromium` is a copy
  of it, from commit `9736e86437c8` of
  [chromium/src](https://chromium.googlesource.com/chromium/src).

The Praenora runtime's open-questions register (`docs/open-questions.md` in its repository)
records the license questions of its providers: OQ-27 for libRoadRunner and LLVM, OQ-29 for
libAntimony.
