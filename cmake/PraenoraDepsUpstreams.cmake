# The upstream builds, as external projects built from the submodules under external/.
#
# Order: LLVM and libroadrunner-deps first, then libRoadRunner (which needs both) and libAntimony
# (which needs libroadrunner-deps); nlohmann/json, then json-schema-validator (which needs it);
# jsoncons and Eigen, which need none of them; TensorStore, which needs nlohmann/json.
# Each project installs into a directory of the bundle during the build; the bundle is
# CMAKE_INSTALL_PREFIX:
#
#   <bundle>/llvm                    LLVM (LLVM_INSTALL_PREFIX for the Praenora runtime)
#   <bundle>/roadrunner              libRoadRunner, with a copy of libroadrunner-deps (libSBML,
#                                    SUNDIALS, POCO, SBMLNetwork, expat, zlib and the others)
#   <bundle>/antimony                libAntimony
#   <bundle>/json-schema-validator   json-schema-validator and nlohmann/json
#   <bundle>/jsoncons                jsoncons
#   <bundle>/eigen                   Eigen
#   <bundle>/tensorstore             TensorStore with the zarr3 driver, and the libraries it needs
#                                    (PRAENORA_DEPS_TENSORSTORE_DEPENDENCIES)
#
# libroadrunner-deps itself installs into the build tree (work/libroadrunner-deps/install):
# libRoadRunner's installation copies it, and libAntimony is built against it.
#
# With MSVC, configuration stops when the build tree's path is too long for cl's object files
# (PRAENORA_DEPS_LONGEST_OBJECT_PATH in cmake/PraenoraDepsVersions.cmake).
#
# Every project gets the same compilers, build type, architecture, deployment target and compiler
# launchers, position-independent code (its static libraries are linked into shared provider
# libraries) and the library directory lib. The steps run in Ninja's console pool, one at a time,
# each with the full parallelism of its own build, and print their output as they run.
#
# Options:
#   PRAENORA_DEPS_LLVM_TARGETS   LLVM_TARGETS_TO_BUILD (default host: the target architecture
#                                only, which is all that libRoadRunner initializes)

include_guard(GLOBAL)
include(ExternalProject)

set(PRAENORA_DEPS_LLVM_TARGETS "host" CACHE STRING
    "LLVM_TARGETS_TO_BUILD of the LLVM build (host builds the target architecture only)")

set(PRAENORA_DEPS_WORK_DIR "${PROJECT_BINARY_DIR}/work")
set(PRAENORA_DEPS_ROADRUNNER_DEPS_PREFIX "${PRAENORA_DEPS_WORK_DIR}/libroadrunner-deps/install")

# The submodules must be checked out, with their own submodules (libroadrunner-deps has some).
foreach(_praenora_deps_marker IN ITEMS
        "llvm/llvm/CMakeLists.txt"
        "libroadrunner-deps/CMakeLists.txt"
        "libroadrunner-deps/third_party/libsbml/CMakeLists.txt"
        "roadrunner/CMakeLists.txt"
        "antimony/CMakeLists.txt"
        "nlohmann-json/CMakeLists.txt"
        "json-schema-validator/CMakeLists.txt"
        "jsoncons/CMakeLists.txt"
        "eigen/CMakeLists.txt"
        "tensorstore/CMakeLists.txt"
        "abseil-cpp/CMakeLists.txt"
        "c-blosc/blosc/blosc.h"
        "half/include/half.hpp"
        "lz4/lib/lz4.h"
        "re2/re2/re2.h"
        "riegeli/riegeli/base/BUILD"
        "snappy/snappy.h"
        "zlib/zlib.h"
        "zstd/lib/zstd.h")
    if(NOT EXISTS "${PROJECT_SOURCE_DIR}/external/${_praenora_deps_marker}")
        message(FATAL_ERROR "external/${_praenora_deps_marker} is missing: the submodules are not "
            "checked out. Run\n  git submodule update --init --recursive --depth 1\nin "
            "${PROJECT_SOURCE_DIR} (docs/building.md).")
    endif()
endforeach()

# The versions of TensorStore's dependencies are those that TensorStore names
# (PRAENORA_DEPS_TENSORSTORE_PINS in cmake/PraenoraDepsVersions.cmake).
foreach(_praenora_deps_pin IN LISTS PRAENORA_DEPS_TENSORSTORE_PINS)
    string(REPLACE "|" ";" _praenora_deps_pin "${_praenora_deps_pin}")
    list(GET _praenora_deps_pin 0 _praenora_deps_component)
    list(GET _praenora_deps_pin 2 _praenora_deps_directory)
    list(GET _praenora_deps_pin 3 _praenora_deps_version)
    set(_praenora_deps_workspace
        "external/tensorstore/third_party/${_praenora_deps_directory}/workspace.bzl")
    file(READ "${PROJECT_SOURCE_DIR}/${_praenora_deps_workspace}" _praenora_deps_text)
    set_property(DIRECTORY APPEND PROPERTY
        CMAKE_CONFIGURE_DEPENDS "${PROJECT_SOURCE_DIR}/${_praenora_deps_workspace}")
    string(FIND "${_praenora_deps_text}" "${_praenora_deps_version}" _praenora_deps_position)
    if(_praenora_deps_position EQUAL -1)
        message(FATAL_ERROR "${_praenora_deps_workspace} does not name "
            "${_praenora_deps_version}, the version of ${_praenora_deps_component} in "
            "cmake/PraenoraDepsVersions.cmake. Update TensorStore and its dependencies together "
            "(docs/building.md#updating-an-upstream-dependency).")
    endif()
endforeach()

# What TensorStore's build needs beyond the other upstream builds: a compiler with the parts of
# C++20 it uses (the minimum versions are those of its installation guide) and Python 3.11, which
# generates its build files.
foreach(_praenora_deps_minimum IN ITEMS "GNU|12" "Clang|16" "AppleClang|15" "MSVC|19.42")
    string(REPLACE "|" ";" _praenora_deps_minimum "${_praenora_deps_minimum}")
    list(GET _praenora_deps_minimum 0 _praenora_deps_compiler)
    list(GET _praenora_deps_minimum 1 _praenora_deps_version)
    if(CMAKE_CXX_COMPILER_ID STREQUAL _praenora_deps_compiler AND
       CMAKE_CXX_COMPILER_VERSION VERSION_LESS _praenora_deps_version)
        message(FATAL_ERROR "TensorStore needs ${_praenora_deps_compiler} "
            "${_praenora_deps_version} or later, not ${CMAKE_CXX_COMPILER_VERSION} "
            "(docs/building.md#requirements).")
    endif()
endforeach()
find_package(Python3 3.11 REQUIRED COMPONENTS Interpreter)

# The program that generates TensorStore's build files compares the paths that CMake gives it with
# those that the operating system reports, and fails when they differ by a symbolic link. Windows
# reports paths as they are given.
if(NOT CMAKE_HOST_WIN32)
    foreach(_praenora_deps_path IN ITEMS "${PROJECT_SOURCE_DIR}" "${PROJECT_BINARY_DIR}")
        file(REAL_PATH "${_praenora_deps_path}" _praenora_deps_real_path)
        if(NOT _praenora_deps_path STREQUAL _praenora_deps_real_path)
            message(FATAL_ERROR "The path\n  ${_praenora_deps_path}\ncontains a symbolic link, "
                "with which TensorStore's build does not work. Configure from the real path\n"
                "  ${_praenora_deps_real_path}\n(docs/building.md#platform-notes).")
        endif()
    endforeach()
endif()

# cl stops with error C1083 when the path of an object file is longer than 259 characters. With
# MSVC, stop here when the longest object file path below the work directory
# (PRAENORA_DEPS_LONGEST_OBJECT_PATH) would be longer, rather than late in the build.
if(MSVC)
    set(_praenora_deps_max_path 259)
    string(LENGTH "${PRAENORA_DEPS_WORK_DIR}/" _praenora_deps_work_length)
    math(EXPR _praenora_deps_object_length
        "${_praenora_deps_work_length} + ${PRAENORA_DEPS_LONGEST_OBJECT_PATH}")
    if(_praenora_deps_object_length GREATER _praenora_deps_max_path)
        math(EXPR _praenora_deps_excess
            "${_praenora_deps_object_length} - ${_praenora_deps_max_path}")
        message(FATAL_ERROR "The path of the build tree is too long for MSVC: the longest object "
            "file path of the upstream builds would have ${_praenora_deps_object_length} "
            "characters, and cl accepts at most ${_praenora_deps_max_path}. Shorten the path of "
            "the build tree\n  ${PROJECT_BINARY_DIR}\nby at least ${_praenora_deps_excess}, for "
            "example with a checkout in a shorter directory, or through a drive letter that subst "
            "maps to the checkout's parent directory (docs/building.md#platform-notes).")
    endif()
endif()

set(_praenora_deps_common_args
    "-DCMAKE_BUILD_TYPE:STRING=${CMAKE_BUILD_TYPE}"
    "-DCMAKE_C_COMPILER:FILEPATH=${CMAKE_C_COMPILER}"
    "-DCMAKE_CXX_COMPILER:FILEPATH=${CMAKE_CXX_COMPILER}"
    "-DCMAKE_INSTALL_LIBDIR:STRING=lib"
    "-DCMAKE_INSTALL_MESSAGE:STRING=LAZY"
    "-DCMAKE_POSITION_INDEPENDENT_CODE:BOOL=ON"
    "-DCMAKE_FIND_USE_PACKAGE_REGISTRY:BOOL=OFF")
if(APPLE)
    list(APPEND _praenora_deps_common_args
        "-DCMAKE_OSX_ARCHITECTURES:STRING=${CMAKE_OSX_ARCHITECTURES}"
        "-DCMAKE_OSX_DEPLOYMENT_TARGET:STRING=${CMAKE_OSX_DEPLOYMENT_TARGET}")
    if(CMAKE_OSX_SYSROOT)
        list(APPEND _praenora_deps_common_args "-DCMAKE_OSX_SYSROOT:PATH=${CMAKE_OSX_SYSROOT}")
    endif()
endif()
foreach(_praenora_deps_launcher IN ITEMS CMAKE_C_COMPILER_LAUNCHER CMAKE_CXX_COMPILER_LAUNCHER)
    if(${_praenora_deps_launcher})
        list(APPEND _praenora_deps_common_args
            "-D${_praenora_deps_launcher}:STRING=${${_praenora_deps_launcher}}")
    endif()
endforeach()
if(DEFINED CMAKE_MSVC_RUNTIME_LIBRARY)
    list(APPEND _praenora_deps_common_args
        "-DCMAKE_MSVC_RUNTIME_LIBRARY:STRING=${CMAKE_MSVC_RUNTIME_LIBRARY}")
endif()

# _praenora_deps_add_upstream(<name> <install dir> [SOURCE_SUBDIR <dir>] [DEPENDS <targets>...]
#                             [ARGS <cache args>...])
function(_praenora_deps_add_upstream name install_dir)
    cmake_parse_arguments(PARSE_ARGV 2 arg "" "SOURCE_SUBDIR" "DEPENDS;ARGS")
    set(extra "")
    if(arg_SOURCE_SUBDIR)
        list(APPEND extra SOURCE_SUBDIR "${arg_SOURCE_SUBDIR}")
    endif()
    if(arg_DEPENDS)
        list(APPEND extra DEPENDS ${arg_DEPENDS})
    endif()
    ExternalProject_Add(${name}
        SOURCE_DIR "${PROJECT_SOURCE_DIR}/external/${name}"
        PREFIX "${PRAENORA_DEPS_WORK_DIR}/${name}"
        BINARY_DIR "${PRAENORA_DEPS_WORK_DIR}/${name}/build"
        INSTALL_DIR "${install_dir}"
        ${extra}
        CMAKE_CACHE_ARGS
            ${_praenora_deps_common_args}
            "-DCMAKE_INSTALL_PREFIX:PATH=${install_dir}"
            ${arg_ARGS}
        BUILD_ALWAYS TRUE
        USES_TERMINAL_CONFIGURE TRUE
        USES_TERMINAL_BUILD TRUE
        USES_TERMINAL_INSTALL TRUE)
endfunction()

# LLVM: the fork's defaults, as in its release builds, except the target list and the optional
# host libraries, which are turned off so that the bundle does not depend on what the build machine
# has installed. libRoadRunner links none of them.
_praenora_deps_add_upstream(llvm "${CMAKE_INSTALL_PREFIX}/llvm"
    SOURCE_SUBDIR llvm
    ARGS
        "-DLLVM_TARGETS_TO_BUILD:STRING=${PRAENORA_DEPS_LLVM_TARGETS}"
        "-DLLVM_ENABLE_BINDINGS:BOOL=OFF"
        "-DLLVM_ENABLE_LIBEDIT:BOOL=OFF"
        "-DLLVM_ENABLE_LIBPFM:BOOL=OFF"
        "-DLLVM_ENABLE_LIBXML2:STRING=OFF"
        "-DLLVM_ENABLE_TERMINFO:BOOL=OFF"
        "-DLLVM_ENABLE_ZLIB:STRING=OFF"
        "-DLLVM_ENABLE_Z3_SOLVER:BOOL=OFF")

# libroadrunner-deps: its defaults, as in its release builds.
_praenora_deps_add_upstream(libroadrunner-deps "${PRAENORA_DEPS_ROADRUNNER_DEPS_PREFIX}")

# libRoadRunner: the C++ libraries only, as the Praenora runtime links them.
_praenora_deps_add_upstream(roadrunner "${CMAKE_INSTALL_PREFIX}/roadrunner"
    DEPENDS llvm libroadrunner-deps
    ARGS
        "-DRR_DEPENDENCIES_INSTALL_PREFIX:PATH=${PRAENORA_DEPS_ROADRUNNER_DEPS_PREFIX}"
        "-DLLVM_INSTALL_PREFIX:PATH=${CMAKE_INSTALL_PREFIX}/llvm"
        "-DBUILD_TESTS:BOOL=OFF"
        "-DBUILD_TEST_TOOLS:BOOL=OFF"
        "-DBUILD_RR_PLUGINS:BOOL=OFF"
        "-DBUILD_PYTHON:BOOL=OFF"
        "-DBUILD_JAVA:BOOL=OFF"
        "-DBUILD_EXAMPLES:BOOL=OFF"
        "-DBUILD_APPS:BOOL=OFF"
        "-DBUILD_DOCS:BOOL=OFF")

# libAntimony: the C library only, with the options the Praenora runtime documents.
_praenora_deps_add_upstream(antimony "${CMAKE_INSTALL_PREFIX}/antimony"
    DEPENDS libroadrunner-deps
    ARGS
        "-DANT_DEPENDENCIES_INSTALL_PREFIX:PATH=${PRAENORA_DEPS_ROADRUNNER_DEPS_PREFIX}"
        "-DWITH_QTANTIMONY:BOOL=OFF"
        "-DWITH_PYTHON:BOOL=OFF"
        "-DWITH_CELLML:BOOL=OFF"
        "-DWITH_GTEST:BOOL=OFF"
        "-DWITH_JULIA:BOOL=OFF")

# nlohmann/json: header-only; its defaults, without its tests. Its options that change the names of
# its symbols (JSON_Diagnostics and the others) keep their defaults, as the Praenora runtime's do.
set(PRAENORA_DEPS_JSON_PREFIX "${CMAKE_INSTALL_PREFIX}/json-schema-validator")
_praenora_deps_add_upstream(nlohmann-json "${PRAENORA_DEPS_JSON_PREFIX}"
    ARGS
        "-DJSON_BuildTests:BOOL=OFF"
        "-DJSON_Install:BOOL=ON")

# json-schema-validator: the static library, as the Praenora runtime linked it, compiled against
# the nlohmann/json above. Its build downloads nlohmann/json when find_package() does not find
# it; FETCHCONTENT_FULLY_DISCONNECTED turns that into an error.
_praenora_deps_add_upstream(json-schema-validator "${PRAENORA_DEPS_JSON_PREFIX}"
    DEPENDS nlohmann-json
    ARGS
        "-Dnlohmann_json_DIR:PATH=${PRAENORA_DEPS_JSON_PREFIX}/share/cmake/nlohmann_json"
        "-DFETCHCONTENT_FULLY_DISCONNECTED:BOOL=ON"
        "-DJSON_VALIDATOR_INSTALL:BOOL=ON"
        "-DJSON_VALIDATOR_BUILD_TESTS:BOOL=OFF"
        "-DJSON_VALIDATOR_BUILD_EXAMPLES:BOOL=OFF"
        "-DJSON_VALIDATOR_SHARED_LIBS:BOOL=OFF")

# jsoncons: header-only; its defaults, without its tests. It installs its headers and its CMake
# package (share/cmake/jsoncons) into a directory of its own: it does not use nlohmann/json.
_praenora_deps_add_upstream(jsoncons "${CMAKE_INSTALL_PREFIX}/jsoncons"
    ARGS
        "-DJSONCONS_BUILD_TESTS:BOOL=OFF")

# Eigen: header-only; the headers, those under unsupported/ among them, and the CMake package
# (share/eigen3/cmake), into a directory of its own.
#
# - EIGEN_BUILD_TESTING, _BLAS, _LAPACK, _DOC and _DEMOS are on by default. The bundle needs none of
#   them. BLAS and LAPACK are libraries with the interfaces of these names, which Eigen itself does
#   not use.
# - EIGEN_BUILD_PKGCONFIG: eigen3.pc names the bundle's directory by its absolute path, which is
#   wrong once the bundle is moved. Eigen does not write it on Windows.
# - EIGEN_PRERELEASE_VERSION: Eigen's build writes the installed header Eigen/Version anew. Without
#   a value for this variable, the header says 5.0.1-dev, although the sources are the release's.
# - CMAKE_EXPORT_PACKAGE_REGISTRY: Eigen's build turns it on, and then registers its build tree in
#   the user's CMake package registry, outside this repository.
_praenora_deps_add_upstream(eigen "${CMAKE_INSTALL_PREFIX}/eigen"
    ARGS
        "-DEIGEN_BUILD_TESTING:BOOL=OFF"
        "-DEIGEN_BUILD_BLAS:BOOL=OFF"
        "-DEIGEN_BUILD_LAPACK:BOOL=OFF"
        "-DEIGEN_BUILD_DOC:BOOL=OFF"
        "-DEIGEN_BUILD_DEMOS:BOOL=OFF"
        "-DEIGEN_BUILD_PKGCONFIG:BOOL=OFF"
        "-DEIGEN_PRERELEASE_VERSION:STRING="
        "-DCMAKE_EXPORT_PACKAGE_REGISTRY:BOOL=OFF")

# TensorStore: the libraries for the parts of its API that need no other dependency, the zarr3
# driver and the key-value store for local files. Its CMake build, which it generates from its Bazel
# files, downloads its dependencies and installs nothing. The files in cmake/tensorstore make it
# use the submodules and add the installation: CMAKE_MODULE_PATH makes TensorStore's build include
# cmake/tensorstore/bazel_to_cmake.cmake in place of its own module of that name.
#
# - PRAENORA_DEPS_TENSORSTORE_TARGETS and PRAENORA_DEPS_RIEGELI_TARGETS, read by these modules, are
#   the Bazel targets to build with what they need. By default TensorStore builds every driver and
#   key-value store, with about 40 dependencies, and riegeli every package, with OpenSSL,
#   protobuf, bzip2 and xz among its dependencies.
# - FETCHCONTENT_FULLY_DISCONNECTED turns a download of a dependency into an error.
# - TENSORSTORE_USE_SYSTEM_NLOHMANN_JSON: the bundle's nlohmann/json, which TensorStore's API uses.
# - TENSORSTORE_USE_SYSTEM_JPEG and _DAV1D: these libraries are not used, but TensorStore's build
#   requires NASM unless they are declared to come from the system.
# - CMAKE_CXX_FLAGS_DEBUG, with MSVC only: CMake's default with /RTCs in place of /RTC1, which is
#   /RTCs and /RTCu. /RTCu reports a variable that is read before anything is assigned to it, and
#   TensorStore does this where the value does not matter: NDIteratorsWithManagedBuffers
#   (tensorstore/internal/nditerable_buffer_management.h) copies the array buffer_kinds, of which it
#   assigns only the elements that are used later, and there may be none. With /RTC1, a Debug build
#   therefore stops when it reads an array converted to another data type. The C code of the
#   dependencies keeps /RTC1.
set(_praenora_deps_tensorstore_flags "")
if(MSVC)
    string(REPLACE "/RTC1" "/RTCs" _praenora_deps_tensorstore_flags "${CMAKE_CXX_FLAGS_DEBUG}")
    string(PREPEND _praenora_deps_tensorstore_flags "-DCMAKE_CXX_FLAGS_DEBUG:STRING=")
endif()
_praenora_deps_add_upstream(tensorstore "${CMAKE_INSTALL_PREFIX}/tensorstore"
    DEPENDS nlohmann-json
    ARGS
        "-DCMAKE_MODULE_PATH:PATH=${PROJECT_SOURCE_DIR}/cmake/tensorstore"
        "-DPython3_EXECUTABLE:FILEPATH=${Python3_EXECUTABLE}"
        "-DFETCHCONTENT_FULLY_DISCONNECTED:BOOL=ON"
        "-DTENSORSTORE_USE_SYSTEM_NLOHMANN_JSON:BOOL=ON"
        "-DTENSORSTORE_USE_SYSTEM_JPEG:BOOL=ON"
        "-DTENSORSTORE_USE_SYSTEM_DAV1D:BOOL=ON"
        ${_praenora_deps_tensorstore_flags}
        "-Dnlohmann_json_DIR:PATH=${PRAENORA_DEPS_JSON_PREFIX}/share/cmake/nlohmann_json"
        "-DPRAENORA_DEPS_TENSORSTORE_TARGETS:STRING=//tensorstore:tensorstore"
            //tensorstore:auto
            //tensorstore:cast
            //tensorstore:downsample
            //tensorstore:index_space
            //tensorstore:open
            //tensorstore:stack
            //tensorstore:virtual_chunked
            //tensorstore/driver/zarr3:zarr3
            //tensorstore/kvstore/file:file
            //tensorstore/serialization:batch
            //tensorstore/serialization:status
            //tensorstore/util:stop_token
        "-DPRAENORA_DEPS_RIEGELI_TARGETS:STRING=//riegeli/base:all"
            //riegeli/bytes:all
            //riegeli/digests:crc32c_digester
            //riegeli/digests:digesting_reader
            //riegeli/digests:digesting_writer
            //riegeli/endian:all
            //riegeli/varint:all
            //riegeli/zlib:all
            //riegeli/zstd:all)
