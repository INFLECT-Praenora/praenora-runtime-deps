# The upstream sources of the bundle, the versions they must produce, their license files and the
# length of the longest object file path their builds write.
#
# Each entry names a submodule under external/, the upstream repository, the tag its pinned commit
# carries (for a commit after a tag, the name that git describe --tags gives it; for a commit that
# no tag leads to, the commit), the version that the installed files must report, and the license
# files that go into the bundle. The bundle step
# (cmake/PraenoraDepsBundle.cmake) reads the installed versions and stops the build when one
# differs from the value here, when a license file is missing, or when an object file path is
# longer than PRAENORA_DEPS_LONGEST_OBJECT_PATH, so a submodule update and this file change
# together (docs/building.md#updating-an-upstream-dependency).
#
# PRAENORA_DEPS_<component>_LICENSES lists files relative to the submodule. The bundle step copies
# each to licenses/<component>/ in the bundle, under the same relative path
# (docs/outputs.md#licenses). PRAENORA_DEPS_<component>_LICENSE_TEXTS lists texts that the sources
# refer to but the submodule does not hold: files in this repository's licenses/<component>/, which
# the bundle step copies to the same directory.
#
# The bundle's own version is project(VERSION) in CMakeLists.txt (docs/outputs.md#versions).

include_guard(GLOBAL)

# Format version of the manifest praenora-runtime-deps.json. Raised when a field is removed or
# changes meaning; adding a field does not raise it.
set(PRAENORA_DEPS_MANIFEST_VERSION 1)

# The components whose sources only TensorStore's build uses. They have no build, no version and no
# directory of their own: their object files are in TensorStore's archives.
set(PRAENORA_DEPS_TENSORSTORE_DEPENDENCIES abseil-cpp c-blosc half lz4 re2 riegeli snappy zlib zstd)

set(PRAENORA_DEPS_COMPONENTS llvm libroadrunner-deps roadrunner antimony nlohmann-json
    json-schema-validator jsoncons eigen tensorstore
    ${PRAENORA_DEPS_TENSORSTORE_DEPENDENCIES})

# The length of the longest path of an object file that the upstream builds write below the work
# directory (build/<preset>/work), counted with the extension .obj. It is SUNDIALS'
# libroadrunner-deps/build/third_party/sundials/src/sunadjointcheckpointscheme/fixed/CMakeFiles/
# sundials_adjointcheckpointscheme_fixed_obj_static.dir/sunadjointcheckpointscheme_fixed.c.obj.
# With MSVC, configuration stops when the work directory's path and this length exceed the 259
# characters that cl accepts (cmake/PraenoraDepsUpstreams.cmake).
set(PRAENORA_DEPS_LONGEST_OBJECT_PATH 186)

# LLVM: the head of the fork's branch release/13.x, six commits after the tag v13.1. Its sources
# differ from v13.1 only in the fork's fix for GCC 13 ("Updates to compile in ubuntu 24"):
# llvm/Support/Signals.h uses uintptr_t without including <cstdint>, which GCC 13's standard
# library no longer includes through <string>, so v13.1 does not compile with GCC 13.
set(PRAENORA_DEPS_llvm_REPOSITORY "https://github.com/sys-bio/llvm-13.x")
set(PRAENORA_DEPS_llvm_REF "v13.1-6-g4cb21e5280cb")
set(PRAENORA_DEPS_llvm_VERSION "13.0.1")
set(PRAENORA_DEPS_llvm_LICENSES "llvm/LICENSE.TXT")

# libroadrunner-deps states no version of its own in its installation (its CMake project version
# is not maintained); the tag identifies it.
set(PRAENORA_DEPS_libroadrunner-deps_REPOSITORY "https://github.com/sys-bio/libroadrunner-deps")
set(PRAENORA_DEPS_libroadrunner-deps_REF "v2.3.7")
set(PRAENORA_DEPS_libroadrunner-deps_VERSION "")
# The license files of the libraries of libroadrunner-deps that libRoadRunner's installation
# copies into the bundle. NLEQ1, NLEQ2 and rr-libstruct have none: NLEQ's terms are in its source
# files and in libRoadRunner's NOTICE.txt, and rr-libstruct states a BSD license in its source
# files (docs/outputs.md#licenses).
set(PRAENORA_DEPS_libroadrunner-deps_LICENSES
    third_party/bzip2/LICENSE
    third_party/clapack/COPYING
    third_party/expat/COPYING
    third_party/libsbml/COPYING.txt
    third_party/libsbml/LICENSE.txt
    third_party/libSEDML/LICENSE.txt
    third_party/NuML/libnuml/LICENSE.txt
    third_party/poco/LICENSE
    third_party/SBMLNetwork/LICENSE
    third_party/sundials/LICENSE
    third_party/sundials/NOTICE
    third_party/zlib/LICENSE)

set(PRAENORA_DEPS_roadrunner_REPOSITORY "https://github.com/sys-bio/roadrunner")
set(PRAENORA_DEPS_roadrunner_REF "v2.11.0")
set(PRAENORA_DEPS_roadrunner_VERSION "2.11.0")
set(PRAENORA_DEPS_roadrunner_LICENSES LICENSE.txt NOTICE.txt)

set(PRAENORA_DEPS_antimony_REPOSITORY "https://github.com/sys-bio/antimony")
set(PRAENORA_DEPS_antimony_REF "v3.3.0")
set(PRAENORA_DEPS_antimony_VERSION "3.3.0")
set(PRAENORA_DEPS_antimony_LICENSES LICENSE.txt)

# json-schema-validator and the nlohmann/json it is compiled against. The Praenora runtime pins the
# same commit of nlohmann/json for the dependencies it can fetch (cmake/PraenoraDependencies.cmake
# in its repository); keep them equal. json-schema-validator is for the versions of the runtime from
# before it validated with jsoncons, at the commit that they pin. nlohmann/json names its version in
# the symbols of every function that takes its types, so the runtime must compile against the
# nlohmann/json of the bundle.
set(PRAENORA_DEPS_nlohmann-json_REPOSITORY "https://github.com/nlohmann/json")
set(PRAENORA_DEPS_nlohmann-json_REF "v3.12.0")
set(PRAENORA_DEPS_nlohmann-json_VERSION "3.12.0")
set(PRAENORA_DEPS_nlohmann-json_LICENSES LICENSE.MIT)

set(PRAENORA_DEPS_json-schema-validator_REPOSITORY
    "https://github.com/pboettch/json-schema-validator")
set(PRAENORA_DEPS_json-schema-validator_REF "2.4.1")
set(PRAENORA_DEPS_json-schema-validator_VERSION "2.4.1")
set(PRAENORA_DEPS_json-schema-validator_LICENSES LICENSE)

# jsoncons: header-only, the JSON Schema validator (draft-07 and 2020-12) that replaces
# json-schema-validator in the Praenora runtime. The runtime pins the same commit for the
# dependencies it can fetch (cmake/PraenoraDependencies.cmake in its repository) and requires
# exactly this version; keep them equal. Its LICENSE covers jsoncons' own code; four headers carry
# the license texts of code they include: MIT (a5hash, Grisu3) and Apache 2.0 (MongoDB's BSON code).
set(PRAENORA_DEPS_jsoncons_REPOSITORY "https://github.com/danielaparker/jsoncons")
set(PRAENORA_DEPS_jsoncons_REF "v1.10.0")
set(PRAENORA_DEPS_jsoncons_VERSION "1.10.0")
set(PRAENORA_DEPS_jsoncons_LICENSES
    LICENSE
    include/jsoncons/nonstd/a5hash.hpp
    include/jsoncons/utility/detail/grisu3.hpp
    include/jsoncons_ext/bson/bson_decimal128.hpp
    include/jsoncons_ext/bson/bson_oid.hpp)

# Eigen: header-only linear algebra. COPYING.README says which license applies: MPL 2.0, and for
# some files those of the other COPYING files (its LICENSE is the text of COPYING.MPL2 again). Seven
# headers carry the terms of code they include, which no COPYING file holds: BSD-style (Half.h:
# Fabian Giesen; AlignedBox.h: Open Source Robotics Foundation; lapacke.h: Intel) and other
# permissive terms (InverseSize4.h: Intel; Eigen_Colamd.h: COLAMD; SparseColEtree.h: SuperLU, the
# same as in the headers of SparseLU; SpecialFunctionsImpl.h: the permission of the author of
# Cephes, the same as in BesselFunctionsImpl.h).
set(PRAENORA_DEPS_eigen_REPOSITORY "https://gitlab.com/libeigen/eigen")
set(PRAENORA_DEPS_eigen_REF "5.0.1")
set(PRAENORA_DEPS_eigen_VERSION "5.0.1")
set(PRAENORA_DEPS_eigen_LICENSES
    COPYING.README
    COPYING.MPL2
    COPYING.APACHE
    COPYING.BSD
    COPYING.MINPACK
    Eigen/src/Core/arch/Default/Half.h
    Eigen/src/Geometry/AlignedBox.h
    Eigen/src/LU/arch/InverseSize4.h
    Eigen/src/OrderingMethods/Eigen_Colamd.h
    Eigen/src/SparseCore/SparseColEtree.h
    Eigen/src/misc/lapacke.h
    unsupported/Eigen/src/SpecialFunctions/SpecialFunctionsImpl.h)

# TensorStore: the zarr v3 driver for local file systems. Its CMake build states no version, so the
# version of its package is the one here; the commit is what identifies the sources. LICENSE also
# holds the terms of the UTF-8 decoder by Bjoern Hoehrmann in tensorstore/internal/utf8.cc, but not
# those of Boost.Rational (Paul Moore), on which tensorstore/util/rational.h is based and which this
# header, a part of the bundle, states.
set(PRAENORA_DEPS_tensorstore_REPOSITORY "https://github.com/google/tensorstore")
set(PRAENORA_DEPS_tensorstore_REF "v0.1.87")
set(PRAENORA_DEPS_tensorstore_VERSION "0.1.87")
set(PRAENORA_DEPS_tensorstore_LICENSES LICENSE tensorstore/util/rational.h)

# TensorStore's dependencies, at the versions that TensorStore names in third_party/<directory>/
# workspace.bzl. Each entry is <component>|<package name in its CMake build>|<directory>|<version>,
# where <version> occurs in the address of the archive that workspace.bzl names. Configuration
# stops when it does not (cmake/PraenoraDepsUpstreams.cmake), so that TensorStore's submodule does
# not move without its dependencies'. nlohmann/json is the bundle's.
set(PRAENORA_DEPS_TENSORSTORE_PINS
    "abseil-cpp|absl|abseil_cpp|dc72c9b1d01d7a53cb913001e468ac72f00bee92"
    "c-blosc|Blosc|org_blosc_cblosc|c8072c21dcce8daf6dd19a0bbae8c53458ad68cc"
    "half|half|net_sourceforge_half|half-2.2.1.zip"
    "lz4|LZ4|lz4|v1.10.0"
    "nlohmann-json|nlohmann_json|nlohmann_json|v3.12.0"
    "re2|Re2|re2|re2-2025-11-05"
    "riegeli|riegeli|riegeli|43b1456a2341b18e3506ad3c01c0f6bf7e37221d"
    "snappy|Snappy|snappy|27ab5f7f518430a021239bc26a5b2fd64affbc7b"
    "zlib|ZLIB|zlib|3246f1b60849cc505e231c5d19d0cbf358093555"
    "zstd|Zstd|zstd|v1.5.7")

set(PRAENORA_DEPS_abseil-cpp_REPOSITORY "https://github.com/abseil/abseil-cpp")
set(PRAENORA_DEPS_abseil-cpp_REF "dc72c9b1d01d7a53cb913001e468ac72f00bee92")
set(PRAENORA_DEPS_abseil-cpp_LICENSES LICENSE)

# The files under LICENSES/ are those of code that c-blosc includes; pthread.c, which it compiles on
# Windows, states its own terms. Its other files under LICENSES/ are of libraries that are
# components here or that the bundle does not hold.
set(PRAENORA_DEPS_c-blosc_REPOSITORY "https://github.com/Blosc/c-blosc")
set(PRAENORA_DEPS_c-blosc_REF "v1.21.6-26-gc8072c21dcce")
set(PRAENORA_DEPS_c-blosc_LICENSES
    LICENSE.txt
    LICENSES/BITSHUFFLE.txt
    LICENSES/FASTLZ.txt
    LICENSES/STDINT.txt
    LICENSES/ZLIB-NG.txt
    blosc/win32/pthread.c)

# half, one header. Its author publishes archives and a Subversion repository on SourceForge, but no
# Git repository. The submodule is a mirror of the Subversion repository; at this commit
# ("Release 2.2.1"), include/half.hpp and LICENSE.txt are identical to those of half-2.2.1.zip, the
# archive that TensorStore names (docs/building.md#tensorstore).
set(PRAENORA_DEPS_half_REPOSITORY "https://github.com/anydsl/half")
set(PRAENORA_DEPS_half_REF "71136bbf9d8dd677855b3b31585240deaf06a7e8")
set(PRAENORA_DEPS_half_LICENSES LICENSE.txt)

# lz4: the library only, which is under the BSD license; its programs are not built.
set(PRAENORA_DEPS_lz4_REPOSITORY "https://github.com/lz4/lz4")
set(PRAENORA_DEPS_lz4_REF "v1.10.0")
set(PRAENORA_DEPS_lz4_LICENSES lib/LICENSE)

# re2: rune.cc carries a notice of Lucent Technologies that must accompany every copy.
set(PRAENORA_DEPS_re2_REPOSITORY "https://github.com/google/re2")
set(PRAENORA_DEPS_re2_REF "2025-11-05")
set(PRAENORA_DEPS_re2_LICENSES LICENSE util/rune.cc)

set(PRAENORA_DEPS_riegeli_REPOSITORY "https://github.com/google/riegeli")
set(PRAENORA_DEPS_riegeli_REF "43b1456a2341b18e3506ad3c01c0f6bf7e37221d")
set(PRAENORA_DEPS_riegeli_LICENSES LICENSE)

# snappy: its C interface has the terms of COPYING with another copyright holder.
set(PRAENORA_DEPS_snappy_REPOSITORY "https://github.com/google/snappy")
set(PRAENORA_DEPS_snappy_REF "1.2.2-55-g27ab5f7f5184")
set(PRAENORA_DEPS_snappy_LICENSES COPYING snappy-c.h)

# zlib: Chromium's copy, which TensorStore uses. It is not the zlib of libroadrunner-deps. LICENSE
# holds zlib's terms. Chromium's additions, such as adler32_simd.c, refer to the file LICENSE of the
# Chromium source repository, which is not in the submodule. LICENSE.chromium is that file,
# unchanged, from https://chromium.googlesource.com/chromium/src at commit
# 9736e86437c8ec3860a3fd552e1fa29336b6108c.
set(PRAENORA_DEPS_zlib_REPOSITORY "https://chromium.googlesource.com/chromium/src/third_party/zlib")
set(PRAENORA_DEPS_zlib_REF "3246f1b60849cc505e231c5d19d0cbf358093555")
set(PRAENORA_DEPS_zlib_LICENSES LICENSE)
set(PRAENORA_DEPS_zlib_LICENSE_TEXTS LICENSE.chromium)

# zstd is under the BSD license (LICENSE) or, at the user's choice, the GPLv2 (COPYING); the bundle
# uses it under the BSD license. It includes libdivsufsort, whose terms are in divsufsort.h.
set(PRAENORA_DEPS_zstd_REPOSITORY "https://github.com/facebook/zstd")
set(PRAENORA_DEPS_zstd_REF "v1.5.7")
set(PRAENORA_DEPS_zstd_LICENSES LICENSE lib/dictBuilder/divsufsort.h)
