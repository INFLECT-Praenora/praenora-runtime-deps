# AGENTS.md

Guide for coding agents and human contributors working in `praenora-runtime-deps`. Read it before
changing anything.

## Purpose

This repository builds dependencies of the
[Praenora runtime](https://github.com/INFLECT-Praenora/praenora-runtime) from source and packages
them as a bundle that the runtime's build consumes: LLVM 13, libRoadRunner 2.11 with
libroadrunner-deps, and libAntimony 3.3, which the runtime's `roadrunner` and `antimony` service
providers link statically, json-schema-validator 2.4 with the nlohmann/json 3.12 it is compiled
against, which every build of the runtime links, jsoncons 1.10, the header-only JSON Schema
validator that replaces json-schema-validator in the runtime, TensorStore 0.1 with its zarr3 driver
and local file storage, for a runtime service that stores zarr v3 arrays, and Eigen 5.0,
header-only, for linear algebra on such arrays in C++. The upstream sources are git submodules; this
repository holds only the build, the packaging, the checks, the workflow that builds and releases
the bundles, and the documentation.

The bundle's layout matches what the Praenora runtime's finders expect, so the runtime builds
against it without changes. Producing bundles that the runtime can consume takes priority over
every other goal.

## Status

Verified on macOS arm64 with AppleClang 17 (Release): the build, the bundle's checks (`ctest`),
and a Debug build of the Praenora runtime with both providers against an unpacked copy of the
archive, with json-schema-validator and nlohmann/json from the bundle, in which all of the
runtime's tests pass; and a Debug build, with both providers, of a version of the runtime that
validates with jsoncons, against the bundle directory with jsoncons and nlohmann/json from the
bundle, in which all of its tests pass. The GitHub Actions workflow
(`.github/workflows/build.yml`), which builds the bundles for pull requests and drafts releases
for automated builds of the Praenora runtime, builds and checks (`ctest`) `linux-x64-release`,
`macos-arm64-release`, `windows-x64-release` and `windows-x64-debug`. Release v0.1.1 holds these
four bundles; the Praenora runtime's workflow builds the runtime with both providers against them,
and its tests pass on each platform. The presets `linux-x64-debug` and `macos-arm64-debug` are not
yet verified.

The bundle with TensorStore, before Eigen was added to it, is verified on Linux x86-64 with GCC 13
(`linux-x64-release`): the build, the bundle's checks, and a Debug build of the Praenora runtime
with both providers against an unpacked copy of the archive, in which none of the runtime's tests
fails. The runtime does not use TensorStore yet. In the GitHub Actions workflow, the build and the
bundle's checks pass for `linux-x64-release`, `macos-arm64-release` and `windows-x64-release`.
`windows-x64-debug` with TensorStore builds there, but its checks are not yet verified
([docs/building.md](docs/building.md#platform-notes)).

The bundle with TensorStore and Eigen (0.3.0) is verified on macOS arm64 with AppleClang 17
(`macos-arm64-release`): the build, the bundle's checks, and a Debug build of the Praenora runtime
with both providers against an unpacked copy of the archive, in which none of the runtime's tests
fails. The runtime does not use Eigen yet. The other presets are not yet verified with Eigen.

## Setup and commands

Requirements: CMake 3.24+, Ninja, Python 3.11+ (a tool of the build only; the bundle neither holds
nor needs Python), Git, and a C and C++ compiler of one toolchain (AppleClang, GCC or Clang, or
MSVC of Visual Studio 2022). Details are in [docs/building.md](docs/building.md).

```sh
git submodule update --init --recursive --depth 1   # the upstream sources, without history
cmake --preset macos-arm64-release                   # or linux-x64-*, windows-x64-*
cmake --build --preset macos-arm64-release           # builds the bundle into install/<preset>
ctest --preset macos-arm64-release                   # bundle.manifest and bundle.consumer
cmake --build --preset macos-arm64-release --target package   # build/<preset>/package/*.tar.xz
```

A full Release build took 12 minutes on a 10-core Apple silicon machine, before TensorStore was
added; later builds check each upstream build for changes. Build trees go to `build/<preset>`,
bundles to `install/<preset>`.

## Repository map

```
LICENSE                   MIT license of this repository's files
licenses/                 license texts for the bundle that no submodule holds, in <component>/
CMakeLists.txt            superbuild: project(VERSION) is the bundle's version
CMakePresets.json         {linux-x64,macos-arm64,windows-x64}-{release,debug}
cmake/
  PraenoraDepsVersions.cmake   upstream repositories, tags, expected versions and license files;
                               the longest object file path; manifest format
  PraenoraDepsPlatform.cmake   OS, architecture, compiler and configuration labels; bundle name
  PraenoraDepsUpstreams.cmake  the external projects and the options passed to each
  PraenoraDepsPackage.cmake    the bundle step target and CPack (target package)
  PraenoraDepsBundle.cmake     the bundle step (script): version checks, manifest, CMake package
  PraenoraRuntimeDepsConfig.cmake.in, PraenoraRuntimeDepsConfigVersion.cmake.in
                               the bundle's CMake package
  tensorstore/                 what TensorStore's CMake build lacks: a module that it includes in
                               place of its own (bazel_to_cmake.cmake), the sources of its
                               dependencies (PraenoraDepsTensorstoreRules.cmake), its installation
                               (PraenoraDepsTensorstorePackage.cmake) and its CMake package
                               (tensorstoreConfig.cmake.in)
tests/                    bundle.manifest (check_manifest.cmake) and bundle.consumer
                          (run_consumer.cmake, consumer/: a project that links the bundle)
external/                 submodules: llvm (sys-bio/llvm-13.x), libroadrunner-deps,
                          roadrunner, antimony (all from github.com/sys-bio), nlohmann-json
                          (nlohmann/json), json-schema-validator (pboettch/json-schema-validator),
                          jsoncons (danielaparker/jsoncons), eigen (libeigen/eigen on gitlab.com),
                          tensorstore (google/tensorstore) and its dependencies: abseil-cpp,
                          c-blosc, half, lz4, re2, riegeli, snappy, zlib, zstd
.github/workflows/
  build.yml               builds, checks and archives the bundles; drafts a release on request
docs/                     building.md (developer guide), outputs.md (layout, names, versions,
                          manifest, CMake package, consumption, licenses), releasing.md (the
                          workflow, its runners and the release procedure)
```

## Conventions

- **Build tools.** The Praenora runtime's: CMake (3.24+, presets version 5), Ninja, CTest, CPack.
  No other build system and no scripts in other languages for the build.
- **Workflow.** One GitHub Actions workflow, `.github/workflows/build.yml`. It prepares each runner
  and runs the commands of the presets; what the build does stays in CMake. Runner labels name
  fixed image versions, never `-latest`, and actions are pinned to commits. A change to the runners
  follows [docs/releasing.md](docs/releasing.md#changing-a-runner-image).
- **CMake style.** Four-space indentation, lines of at most 100 characters, lowercase commands.
  Variables of this project start with `PRAENORA_DEPS_`; functions and macros with
  `praenora_deps_` (`_praenora_deps_` when internal to one file). Each file under `cmake/` starts
  with a comment that says what it does and what it defines.
- **Upstream builds.** Every option passed to an upstream build is set in
  `cmake/PraenoraDepsUpstreams.cmake` and explained in
  [docs/building.md](docs/building.md#what-the-build-does). Keep upstream defaults unless the
  bundle needs otherwise, and say why where an option differs.
- **Labels.** Platform names are the Praenora runtime's: `linux`, `macos`, `windows`; `x86_64`,
  `arm64`. A new label goes into the bundle name only if no field then contains `-`.
- **Text.** UTF-8 and LF line endings. Documentation is concise and factual: plain sentences, no
  idioms or figurative language. Mark anything not verified as "not yet verified".

## Change rules

- **Upstream updates.** A submodule commit, its entry in `cmake/PraenoraDepsVersions.cmake`, the
  bundle's version and the documentation change together
  ([docs/building.md](docs/building.md#updating-an-upstream-dependency)). Use the upstream
  combinations that libRoadRunner's release workflow names, and for json-schema-validator,
  nlohmann/json and jsoncons the commits that the Praenora runtime pins. TensorStore moves
  together with its dependencies, to the versions that TensorStore names. The runtime accepts
  libRoadRunner 2.11.x, LLVM 13 and libAntimony 3.3.x only, and exactly the jsoncons version it
  pins; check its finders before moving past them.
- **TensorStore's version.** Keep it equal to the version of the Python package `tensorstore` in
  [praenora-runtime-pyenv](https://github.com/INFLECT-Praenora/praenora-runtime-pyenv), so that the
  C++ and Python modules of the Praenora runtime get the same behavior: a change of the version in
  one repository needs the matching change in the other. praenora-runtime-pyenv does not hold the
  package yet ([issue 11](https://github.com/INFLECT-Praenora/praenora-runtime-pyenv/issues/11)).
- **Licenses.** This repository's files are under the MIT license (`LICENSE`). The libraries keep
  their upstream licenses: each component's license files are listed in
  `cmake/PraenoraDepsVersions.cmake` and copied into the bundle's `licenses/`. A text that a
  submodule does not hold is copied unchanged from its owner into `licenses/<component>/`, with its
  source named in `cmake/PraenoraDepsVersions.cmake`. A new component, or an upstream update that
  adds, moves or changes a license file, updates that list and the table in
  [docs/outputs.md](docs/outputs.md#licenses) together.
- **nlohmann/json.** json-schema-validator, TensorStore and every consumer of them must compile
  against one nlohmann/json version, because nlohmann/json names its version in its symbols. Keep
  the bundle's `json-schema-validator` directory first in `consumer.cmake_prefix_path`, and keep
  nlohmann/json's options that change its symbol names at their defaults.
- **Versions.** Raise the bundle's version in `CMakeLists.txt` with every change to what a consumer
  links or finds, following [docs/outputs.md](docs/outputs.md#versions). Raise
  `PRAENORA_DEPS_MANIFEST_VERSION` when a manifest member is removed or changes meaning.
- **Consumers.** The layout, the manifest members and the CMake package's variables are an
  interface of the Praenora runtime's build. Change them only together with
  [docs/outputs.md](docs/outputs.md), and check the runtime against the new bundle.
- **Releases.** Bundles are published only as releases that the workflow drafts from `main` and an
  administrator publishes, following [docs/releasing.md](docs/releasing.md). A published release
  never changes; a rebuilt bundle gets a new version.
- **Verification.** Before reporting a change as done, build the bundle, run `ctest`, and, for any
  change to the libraries or the layout, build and test the Praenora runtime with both providers
  against it.
- **Documentation.** A change updates its code, checks and documentation in the same commit.
  Documents refer to the Praenora runtime by its repository URL and by paths inside that
  repository, never by a path on a local machine.

## Prohibitions

- No changes inside `external/`: the bundle is built from upstream commits only. Fixes go upstream;
  a submodule moves only to an upstream commit. The one exception is `external/half`, a mirror that
  others maintain: TensorStore's API needs `half`, and its author has no Git repository. It moves
  only to a commit at which `include/half.hpp` and `LICENSE.txt` are identical to those in the
  release archive that TensorStore names ([docs/building.md](docs/building.md#tensorstore)).
- No copies of upstream sources outside the submodules, and no downloads during the build.
- Never commit build trees, bundles, archives or `CMakeUserPresets.json`.
- No release, tag `v*` or release asset made by hand.
- Agent instructions live in this file only.
