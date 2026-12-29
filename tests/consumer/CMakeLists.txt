# The consumer project of the test bundle.consumer (tests/run_consumer.cmake).
#
# It finds the bundle as the Praenora runtime's build can: find_package(PraenoraRuntimeDeps), then
# json-schema-validator, nlohmann/json, jsoncons (exactly the bundle's version, as the runtime
# requests it), Eigen and TensorStore (likewise) by their packages, which must come from the bundle,
# libRoadRunner's CMake package and the packages its static library links, and libAntimony and
# SBMLNetwork by header and library, all through PraenoraRuntimeDeps_PREFIX_PATH, under the names
# the upstream builds give them on each platform. It links one program against all of them,
# compiled on Windows with the definitions that libSBML's and libAntimony's headers need for a
# static link, and checks that the bundle's CMake package refuses requests it cannot satisfy.
#
# TensorStore is linked into a shared library of its own (zarr.cpp) that a second program loads, as
# the runtime's service providers link their engines. It is not in the first program because
# libroadrunner-deps holds another zlib. Eigen, which is header-only, is in both (matrix.cpp).

cmake_minimum_required(VERSION 3.24)
project(praenora_deps_consumer LANGUAGES C CXX)

find_package(PraenoraRuntimeDeps ${PRAENORA_DEPS_REQUESTED_VERSION} CONFIG REQUIRED)
message(STATUS "PraenoraRuntimeDeps ${PraenoraRuntimeDeps_VERSION} at ${PraenoraRuntimeDeps_ROOT} "
    "(${PraenoraRuntimeDeps_PACKAGE_NAME})")
list(PREPEND CMAKE_PREFIX_PATH ${PraenoraRuntimeDeps_PREFIX_PATH})

# json-schema-validator, nlohmann/json, jsoncons, Eigen and TensorStore, from the bundle and of the
# bundle's versions.
find_package(nlohmann_json CONFIG REQUIRED)
find_package(nlohmann_json_schema_validator CONFIG REQUIRED)
find_package(jsoncons ${PraenoraRuntimeDeps_JSONCONS_VERSION} EXACT CONFIG REQUIRED)
find_package(Eigen3 ${PraenoraRuntimeDeps_EIGEN_VERSION} EXACT CONFIG REQUIRED)
find_package(tensorstore ${PraenoraRuntimeDeps_TENSORSTORE_VERSION} EXACT CONFIG REQUIRED)
foreach(pair IN ITEMS "nlohmann_json|NLOHMANN_JSON|JSON_SCHEMA_VALIDATOR"
                      "nlohmann_json_schema_validator|JSON_SCHEMA_VALIDATOR|JSON_SCHEMA_VALIDATOR"
                      "jsoncons|JSONCONS|JSONCONS" "Eigen3|EIGEN|EIGEN"
                      "tensorstore|TENSORSTORE|TENSORSTORE")
    string(REPLACE "|" ";" pair "${pair}")
    list(GET pair 0 package)
    list(GET pair 1 variable)
    list(GET pair 2 prefix_variable)
    set(prefix "${PraenoraRuntimeDeps_${prefix_variable}_PREFIX}")
    string(FIND "${${package}_DIR}/" "${prefix}/" position)
    if(NOT position EQUAL 0)
        message(FATAL_ERROR "${package} was found at ${${package}_DIR}, not in the bundle "
            "(${prefix}).")
    endif()
    if(NOT ${package}_VERSION STREQUAL PraenoraRuntimeDeps_${variable}_VERSION)
        message(FATAL_ERROR "${package} is ${${package}_VERSION}; the bundle states "
            "${PraenoraRuntimeDeps_${variable}_VERSION}.")
    endif()
    message(STATUS "${package} ${${package}_VERSION} at ${${package}_DIR}")
endforeach()

if(WIN32)
    set(sbml_package libsbml-static)
else()
    set(sbml_package sbml-static)
endif()

# The packages libRoadRunner's static library links, then libRoadRunner itself. Its package files
# do not find their dependencies.
find_package(ZLIB CONFIG REQUIRED COMPONENTS static)
find_package(bzip2 CONFIG QUIET)
find_package(expat CONFIG REQUIRED)
# libSBML's package finds expat with libSBML's own FindEXPAT module, which searches the names
# expat and libexpat only, not those of the bundle's expat on Windows (libexpatMD, libexpatdMD for
# Debug). As libRoadRunner's and libAntimony's builds do, EXPAT_LIBRARY and EXPAT_INCLUDE_DIR are
# set from expat's package first; the module then uses them.
get_target_property(EXPAT_LIBRARY expat::expat LOCATION)
get_target_property(EXPAT_INCLUDE_DIR expat::expat INTERFACE_INCLUDE_DIRECTORIES)
foreach(package IN ITEMS ${sbml_package} rr-libstruct clapack nleq1 nleq2 PocoFoundation PocoNet
                         PocoXML SUNDIALS roadrunner-static)
    find_package(${package} CONFIG REQUIRED)
endforeach()

# libAntimony and SBMLNetwork have no package. On Windows their static libraries keep the prefix
# lib, and SBMLNetwork's ends in md, or mdd for Debug (the MSVC runtime library).
find_path(ANTIMONY_INCLUDE_DIR antimony_api.h REQUIRED NO_CACHE)
find_library(ANTIMONY_LIBRARY NAMES antimony-static libantimony-static REQUIRED NO_CACHE)
find_path(SBMLNETWORK_INCLUDE_DIR sbmlnetwork/libsbmlnetwork_common.h REQUIRED NO_CACHE)
find_library(SBMLNETWORK_LIBRARY
    NAMES sbmlnetwork-static libsbmlnetwork-static libsbmlnetwork-staticmd libsbmlnetwork-staticmdd
    REQUIRED NO_CACHE)
add_library(consumer::sbmlnetwork STATIC IMPORTED)
set_target_properties(consumer::sbmlnetwork PROPERTIES
    IMPORTED_LOCATION "${SBMLNETWORK_LIBRARY}"
    IMPORTED_LINK_INTERFACE_LANGUAGES CXX
    INTERFACE_INCLUDE_DIRECTORIES "${SBMLNETWORK_INCLUDE_DIR}"
    INTERFACE_LINK_LIBRARIES "${sbml_package};${CMAKE_DL_LIBS}")
add_library(consumer::antimony STATIC IMPORTED)
set_target_properties(consumer::antimony PROPERTIES
    IMPORTED_LOCATION "${ANTIMONY_LIBRARY}"
    IMPORTED_LINK_INTERFACE_LANGUAGES CXX
    INTERFACE_INCLUDE_DIRECTORIES "${ANTIMONY_INCLUDE_DIR}"
    INTERFACE_LINK_LIBRARIES "consumer::sbmlnetwork;${sbml_package}")

# On Windows, the headers of libSBML and libAntimony declare their functions
# __declspec(dllimport) unless a definition says otherwise. A call then refers to __imp_<name>,
# which only the import library of a DLL defines, not the bundle's static libraries. libSBML's
# headers omit the attribute with LIBSBML_STATIC and LIBLAX_STATIC, which libRoadRunner's build
# defines and libSBML's package does not. libAntimony's header (libutil.h) has no definition for a
# static library: with LIB_EXPORTS it declares its functions __declspec(dllexport), and calls refer
# to the names the static library defines, as in the programs libAntimony's own build links.
if(WIN32)
    set_property(TARGET ${sbml_package} APPEND PROPERTY
        INTERFACE_COMPILE_DEFINITIONS LIBSBML_STATIC LIBLAX_STATIC)
    set_property(TARGET consumer::antimony APPEND PROPERTY
        INTERFACE_COMPILE_DEFINITIONS LIB_EXPORTS)
endif()

add_executable(praenora_deps_consumer consumer.cpp matrix.cpp unattended.cpp)
target_compile_features(praenora_deps_consumer PRIVATE cxx_std_17)
target_include_directories(praenora_deps_consumer PRIVATE
    "${PraenoraRuntimeDeps_LLVM_INSTALL_PREFIX}/include")
target_link_libraries(praenora_deps_consumer PRIVATE
    consumer::antimony roadrunner-static::roadrunner-static
    nlohmann_json_schema_validator::validator nlohmann_json::nlohmann_json jsoncons::jsoncons
    Eigen3::Eigen)
target_compile_definitions(praenora_deps_consumer PRIVATE
    "EXPECTED_LLVM=\"${PraenoraRuntimeDeps_LLVM_VERSION}\""
    "EXPECTED_ROADRUNNER=\"${PraenoraRuntimeDeps_ROADRUNNER_VERSION}\""
    "EXPECTED_ANTIMONY=\"${PraenoraRuntimeDeps_ANTIMONY_VERSION}\""
    "EXPECTED_LIBSBML=\"${PraenoraRuntimeDeps_LIBSBML_VERSION}\""
    "EXPECTED_SBMLNETWORK=\"${PraenoraRuntimeDeps_SBMLNETWORK_VERSION}\""
    "EXPECTED_NLOHMANN_JSON=\"${PraenoraRuntimeDeps_NLOHMANN_JSON_VERSION}\""
    "EXPECTED_JSONCONS=\"${PraenoraRuntimeDeps_JSONCONS_VERSION}\""
    "EXPECTED_EIGEN=\"${PraenoraRuntimeDeps_EIGEN_VERSION}\"")

# praenora_deps_add_zarr_consumer(<name>): the program <name> and the shared library <name>_library
# that links TensorStore and uses Eigen. The language settings are the runtime's;
# tensorstore::all_drivers raises the standard to C++20, which TensorStore's headers need.
function(praenora_deps_add_zarr_consumer name)
    add_library(${name}_library SHARED zarr.cpp matrix.cpp)
    set_target_properties(${name}_library PROPERTIES
        CXX_STANDARD 17
        CXX_STANDARD_REQUIRED ON
        CXX_EXTENSIONS OFF
        CXX_VISIBILITY_PRESET hidden
        VISIBILITY_INLINES_HIDDEN ON)
    target_link_libraries(${name}_library PRIVATE tensorstore::all_drivers Eigen3::Eigen)
    # The visibility settings do not apply to the code of the static libraries. As in the runtime's
    # providers, an export list keeps their symbols inside the library.
    if(APPLE)
        target_link_options(${name}_library PRIVATE "LINKER:-exported_symbol,_check_zarr")
    elseif(NOT WIN32)
        target_link_options(${name}_library PRIVATE
            "LINKER:--version-script=${CMAKE_CURRENT_SOURCE_DIR}/zarr.map"
            "LINKER:-z,defs")
    endif()
    add_executable(${name} zarr_main.cpp unattended.cpp)
    target_link_libraries(${name} PRIVATE ${name}_library)
    # The DLL is loaded when check_zarr is called, not before main, so that unattended.cpp also
    # applies to its initialization.
    if(WIN32)
        target_link_libraries(${name} PRIVATE delayimp)
        target_link_options(${name} PRIVATE "/DELAYLOAD:$<TARGET_FILE_NAME:${name}_library>")
    endif()
endfunction()

praenora_deps_add_zarr_consumer(praenora_deps_zarr_consumer)
# On Linux and macOS, Debug builds of the runtime link the Release bundle, so the same sources must
# also work when they are compiled with assertions, which change some of Abseil's inline functions.
if(NOT WIN32)
    praenora_deps_add_zarr_consumer(praenora_deps_zarr_consumer_assertions)
    target_compile_options(praenora_deps_zarr_consumer_assertions_library PRIVATE -UNDEBUG -O0)
endif()

# The version file refuses what the bundle cannot satisfy. Each case overrides variables in a
# function scope only.
function(expect_refused description version)
    foreach(assignment IN LISTS ARGN)
        string(REGEX MATCH "^([^=]+)=(.*)$" _ "${assignment}")
        set(${CMAKE_MATCH_1} "${CMAKE_MATCH_2}")
    endforeach()
    find_package(PraenoraRuntimeDeps ${version} CONFIG QUIET)
    if(PraenoraRuntimeDeps_FOUND)
        message(FATAL_ERROR "The bundle was accepted for ${description}.")
    endif()
    message(STATUS "Refused as expected: ${description}")
endfunction()

string(REGEX MATCH "^([0-9]+)\\.([0-9]+)" _ "${PraenoraRuntimeDeps_VERSION}")
math(EXPR newer_minor "${CMAKE_MATCH_2} + 1")
math(EXPR newer_major "${CMAKE_MATCH_1} + 1")
expect_refused("version ${CMAKE_MATCH_1}.${newer_minor}" "${CMAKE_MATCH_1}.${newer_minor}")
expect_refused("version ${newer_major}.0" "${newer_major}.0")
if(PraenoraRuntimeDeps_OS STREQUAL "linux")
    expect_refused("another operating system" "" CMAKE_SYSTEM_NAME=Windows)
else()
    expect_refused("another operating system" "" CMAKE_SYSTEM_NAME=Linux)
endif()
if(PraenoraRuntimeDeps_ARCH STREQUAL "arm64")
    set(other_arch x86_64)
else()
    set(other_arch arm64)
endif()
expect_refused("another architecture" ""
    CMAKE_OSX_ARCHITECTURES=${other_arch} CMAKE_SYSTEM_PROCESSOR=${other_arch}
    CMAKE_CXX_COMPILER_ARCHITECTURE_ID=${other_arch})
if(PraenoraRuntimeDeps_OS_MIN_VERSION AND PraenoraRuntimeDeps_OS_MIN_VERSION VERSION_GREATER 11.0)
    expect_refused("macOS deployment target 11.0" "" CMAKE_OSX_DEPLOYMENT_TARGET=11.0)
endif()
