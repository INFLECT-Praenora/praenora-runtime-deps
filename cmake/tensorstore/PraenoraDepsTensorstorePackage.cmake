# The installation of TensorStore: two static libraries, the headers and a CMake package.
#
# Included in TensorStore's CMakeLists.txt by PraenoraDepsTensorstoreRules.cmake, after the targets
# of TensorStore and its dependencies are defined. TensorStore's build has no installation rules
# and makes several hundred static libraries, one for each Bazel target. This file
# 1. follows the link dependencies of PRAENORA_DEPS_TENSORSTORE_TARGETS and stops at anything it
#    does not know, so that a new requirement of consumers does not go unnoticed;
# 2. makes two libraries of the object files of these static libraries: tensorstore, and
#    tensorstore_drivers with those whose static initializers register the drivers, codecs and
#    context resources. Nothing refers to the latter by name, so consumers must link that library
#    whole;
# 3. collects the headers: those of TensorStore's public API, and all that they include from
#    TensorStore, Abseil, riegeli and half; and
# 4. installs the libraries, the headers and the package tensorstore (tensorstoreConfig.cmake.in).

include_guard(GLOBAL)
include(CheckCXXSourceCompiles)
include(CMakePackageConfigHelpers)

# 1. The link dependencies.
#
# What consumers must know of a target are the libraries and link options of its interface and, if
# its headers are installed, the compile definitions and options. Libraries of the system are passed
# on. Of the rest, these are known and passed on: NOMINMAX (windows.h must not define macros named
# min and max), the options about sized deallocation and hidden friends, which change what C++ code
# means, and the frameworks of macOS. These are known and left out: warnings of the compiler (but
# not -Wa, -Wl and -Wp, which pass options to the assembler, linker and preprocessor) and of
# Microsoft's linker, colors and /bigobj, which consumers decide for themselves; -pthread, which
# Threads::Threads passes on; and kernel32.lib, which CMake links with MSVC by default.
set(_praenora_deps_passed_on
    "^(NOMINMAX|-fsized-deallocation|/Zc:(sizedDealloc|hiddenFriend)|-Wl,-framework,[A-Za-z]+)$")
string(CONCAT _praenora_deps_left_out
    "^(-W([^alp]|[alp][^,]).*|/wd[0-9]+|-ignore:[0-9]+|-fdiagnostics-color=always|/bigobj|-pthread|"
    "-DEFAULTLIB:kernel32\\.lib)$")
# The dependencies whose headers are not installed.
set(_praenora_deps_without_headers "/_deps/(blosc|lz4|re2|snappy|zlib|zstd)-(src|build)(/|$)")

# _praenora_deps_unwrap(<out> <item>): <item> without the generator expressions around it that are
# known when the project is configured: conditions with BOOL, PLATFORM_ID and COMPILE_LANGUAGE, and
# LINK_ONLY and LINK_LIBRARY. Empty when a condition is false.
function(_praenora_deps_unwrap out item)
    while(item MATCHES "^\\$<")
        if(item MATCHES "^\\$<LINK_ONLY:(.*)>$" OR item MATCHES "^\\$<COMPILE_ONLY:(.*)>$")
            string(REGEX REPLACE "^\\$<[A-Z_]+:(.*)>$" "\\1" item "${item}")
        elseif(item MATCHES "^\\$<LINK_LIBRARY:[A-Za-z_]+,([^,]*)>$")
            set(item "${CMAKE_MATCH_1}")
        elseif(item MATCHES "^\\$<\\$<COMPILE_LANGUAGE:[A-Z,]+>:(.*)>$")
            set(item "${CMAKE_MATCH_1}")
        elseif(item MATCHES "^\\$<\\$<BOOL:([^>]*)>:(.*)>$")
            set(condition "${CMAKE_MATCH_1}")
            set(item "${CMAKE_MATCH_2}")
            if(NOT condition)
                set(item "")
            endif()
        elseif(item MATCHES "^\\$<\\$<PLATFORM_ID:([^>]*)>:(.*)>$")
            string(REPLACE "," ";" platforms "${CMAKE_MATCH_1}")
            set(item "${CMAKE_MATCH_2}")
            if(NOT CMAKE_SYSTEM_NAME IN_LIST platforms)
                set(item "")
            endif()
        else()
            message(FATAL_ERROR "TensorStore's build uses the generator expression ${item}, which "
                "${CMAKE_CURRENT_FUNCTION_LIST_FILE} does not know.")
        endif()
    endwhile()
    set(${out} "${item}" PARENT_SCOPE)
endfunction()

# The CMake target of the Bazel target //<package>/<path>:<name> is <package>_<path>_<name>, in
# which <path> and <name> are written once when they are the same.
set(_praenora_deps_queue "")
foreach(_praenora_deps_target IN LISTS PRAENORA_DEPS_TENSORSTORE_TARGETS)
    if(NOT _praenora_deps_target MATCHES "^//tensorstore(.*):([^:/]+)$")
        message(FATAL_ERROR "${_praenora_deps_target} is not a target of //tensorstore.")
    endif()
    set(_praenora_deps_path "${CMAKE_MATCH_1}/")
    set(_praenora_deps_name "${CMAKE_MATCH_2}")
    if(NOT _praenora_deps_path MATCHES "/${_praenora_deps_name}/$")
        string(APPEND _praenora_deps_path "${_praenora_deps_name}/")
    endif()
    string(REGEX REPLACE "/$" "" _praenora_deps_path "tensorstore${_praenora_deps_path}")
    string(REPLACE "/" "_" _praenora_deps_path "${_praenora_deps_path}")
    if(NOT TARGET ${_praenora_deps_path})
        message(FATAL_ERROR "TensorStore's build defines no target ${_praenora_deps_path} for "
            "${_praenora_deps_target}.")
    endif()
    list(APPEND _praenora_deps_queue ${_praenora_deps_path})
endforeach()

set(_praenora_deps_seen "")
set(_praenora_deps_libraries "")
set(_praenora_deps_registrations "")
set(_praenora_deps_link_items "")
set(_praenora_deps_compile_definitions "")
set(_praenora_deps_compile_options "")
while(_praenora_deps_queue)
    list(POP_FRONT _praenora_deps_queue _praenora_deps_item)
    _praenora_deps_unwrap(_praenora_deps_item "${_praenora_deps_item}")
    if(_praenora_deps_item STREQUAL "" OR _praenora_deps_item IN_LIST _praenora_deps_seen)
        continue()
    endif()
    list(APPEND _praenora_deps_seen "${_praenora_deps_item}")

    # Libraries of the system by name, linker options, and the two packages that consumers find. A
    # library's path would be one of the build machine.
    if(NOT TARGET "${_praenora_deps_item}")
        if(_praenora_deps_item MATCHES "::")
            message(FATAL_ERROR "TensorStore links ${_praenora_deps_item}, which is no target.")
        endif()
        string(REGEX REPLACE "^-l" "" _praenora_deps_item "${_praenora_deps_item}")
        if(_praenora_deps_item MATCHES "^(-|/|[A-Za-z]:)" AND
           NOT _praenora_deps_item MATCHES "${_praenora_deps_passed_on}")
            if(NOT _praenora_deps_item MATCHES "${_praenora_deps_left_out}")
                message(FATAL_ERROR "TensorStore links with ${_praenora_deps_item}. Decide in "
                    "${CMAKE_CURRENT_LIST_DIR}/PraenoraDepsTensorstorePackage.cmake whether the "
                    "package passes it on.")
            endif()
            continue()
        endif()
        list(APPEND _praenora_deps_link_items "${_praenora_deps_item}")
        continue()
    endif()
    get_target_property(_praenora_deps_value "${_praenora_deps_item}" ALIASED_TARGET)
    if(_praenora_deps_value)
        list(PREPEND _praenora_deps_queue "${_praenora_deps_value}")
        continue()
    endif()
    get_target_property(_praenora_deps_value "${_praenora_deps_item}" IMPORTED)
    if(_praenora_deps_value)
        if(NOT _praenora_deps_item MATCHES "^(Threads::Threads|nlohmann_json::nlohmann_json)$")
            message(FATAL_ERROR "TensorStore links ${_praenora_deps_item}, which the package "
                "tensorstore does not find for consumers.")
        endif()
        list(APPEND _praenora_deps_link_items "${_praenora_deps_item}")
        continue()
    endif()

    get_target_property(_praenora_deps_value "${_praenora_deps_item}" TYPE)
    if(_praenora_deps_value STREQUAL "STATIC_LIBRARY")
        if(_praenora_deps_item MATCHES "\\.alwayslink$")
            list(APPEND _praenora_deps_registrations "${_praenora_deps_item}")
        else()
            list(APPEND _praenora_deps_libraries "${_praenora_deps_item}")
        endif()
    elseif(NOT _praenora_deps_value STREQUAL "INTERFACE_LIBRARY")
        message(FATAL_ERROR "TensorStore links ${_praenora_deps_item}, a target of type "
            "${_praenora_deps_value}, not a static library.")
    endif()
    foreach(_praenora_deps_property IN ITEMS LINK_LIBRARIES INTERFACE_LINK_LIBRARIES)
        get_target_property(_praenora_deps_value "${_praenora_deps_item}"
            ${_praenora_deps_property})
        if(_praenora_deps_value)
            list(APPEND _praenora_deps_queue ${_praenora_deps_value})
        endif()
    endforeach()

    set(_praenora_deps_kinds compile_definitions compile_options link_options)
    get_target_property(_praenora_deps_value "${_praenora_deps_item}" SOURCE_DIR)
    if(_praenora_deps_value MATCHES "${_praenora_deps_without_headers}")
        set(_praenora_deps_kinds link_options)
    endif()
    foreach(_praenora_deps_kind IN LISTS _praenora_deps_kinds)
        string(TOUPPER "INTERFACE_${_praenora_deps_kind}" _praenora_deps_property)
        get_target_property(_praenora_deps_value "${_praenora_deps_item}"
            ${_praenora_deps_property})
        if(NOT _praenora_deps_value)
            continue()
        endif()
        foreach(_praenora_deps_setting IN LISTS _praenora_deps_value)
            _praenora_deps_unwrap(_praenora_deps_setting "${_praenora_deps_setting}")
            if(_praenora_deps_setting MATCHES "${_praenora_deps_passed_on}" AND
               NOT _praenora_deps_kind STREQUAL "link_options")
                list(APPEND _praenora_deps_${_praenora_deps_kind} "${_praenora_deps_setting}")
            elseif(_praenora_deps_setting AND
                   NOT _praenora_deps_setting MATCHES "${_praenora_deps_left_out}")
                message(FATAL_ERROR "${_praenora_deps_item} requires ${_praenora_deps_setting} of "
                    "what links it. Decide in ${CMAKE_CURRENT_LIST_DIR}/"
                    "PraenoraDepsTensorstorePackage.cmake whether the package passes it on.")
            endif()
        endforeach()
    endforeach()
endwhile()
list(REMOVE_DUPLICATES _praenora_deps_link_items)
list(REMOVE_DUPLICATES _praenora_deps_compile_definitions)
list(REMOVE_DUPLICATES _praenora_deps_compile_options)

# 2. The two libraries.
foreach(_praenora_deps_pair IN ITEMS "tensorstore|libraries" "tensorstore_drivers|registrations")
    string(REPLACE "|" ";" _praenora_deps_pair "${_praenora_deps_pair}")
    list(GET _praenora_deps_pair 0 _praenora_deps_name)
    list(GET _praenora_deps_pair 1 _praenora_deps_kind)
    set(_praenora_deps_targets ${_praenora_deps_${_praenora_deps_kind}})
    list(LENGTH _praenora_deps_targets _praenora_deps_count)
    if(_praenora_deps_count EQUAL 0)
        message(FATAL_ERROR "TensorStore's build has no targets for ${_praenora_deps_name}.")
    endif()
    message(STATUS "${_praenora_deps_name}: the object files of ${_praenora_deps_count} libraries")
    list(TRANSFORM _praenora_deps_targets REPLACE "(.+)" "$<TARGET_OBJECTS:\\1>")
    add_library(praenora_deps_${_praenora_deps_name} STATIC ${_praenora_deps_targets})
    set_target_properties(praenora_deps_${_praenora_deps_name} PROPERTIES
        OUTPUT_NAME ${_praenora_deps_name}
        LINKER_LANGUAGE CXX)
endforeach()
message(STATUS "tensorstore: consumers link ${_praenora_deps_link_items}, with the definitions "
    "'${_praenora_deps_compile_definitions}' and the options '${_praenora_deps_compile_options}'")

# 3. The headers.
#
# _praenora_deps_header_directory(<out> <header>): the directory below which <header> is found, or
# empty for a header of none of the four libraries.
function(_praenora_deps_header_directory out header)
    set(directory "")
    if(header MATCHES "^tensorstore/")
        set(directory "${PROJECT_SOURCE_DIR}")
    elseif(header MATCHES "^absl/")
        set(directory "${PRAENORA_DEPS_REPOSITORY_DIR}/external/abseil-cpp")
    elseif(header MATCHES "^riegeli/")
        set(directory "${PRAENORA_DEPS_REPOSITORY_DIR}/external/riegeli")
    elseif(header STREQUAL "half.hpp")
        set(directory "${PRAENORA_DEPS_REPOSITORY_DIR}/external/half/include")
    endif()
    set(${out} "${directory}" PARENT_SCOPE)
endfunction()

# The public API, apart from what tests use and what needs libraries that the bundle does not hold:
# protobuf and Abseil's command line flags.
file(GLOB _praenora_deps_headers LIST_DIRECTORIES false RELATIVE "${PROJECT_SOURCE_DIR}"
    "${PROJECT_SOURCE_DIR}/tensorstore/*.h"
    "${PROJECT_SOURCE_DIR}/tensorstore/index_space/*.h"
    "${PROJECT_SOURCE_DIR}/tensorstore/kvstore/*.h"
    "${PROJECT_SOURCE_DIR}/tensorstore/serialization/*.h"
    "${PROJECT_SOURCE_DIR}/tensorstore/util/*.h")
list(FILTER _praenora_deps_headers EXCLUDE REGEX
    "/(mock|test)_|test_?util\\.h$|/(json_absl_flag|protobuf)\\.h$")
set(_praenora_deps_queue ${_praenora_deps_headers})
while(_praenora_deps_queue)
    list(POP_FRONT _praenora_deps_queue _praenora_deps_header)
    _praenora_deps_header_directory(_praenora_deps_directory "${_praenora_deps_header}")
    file(STRINGS "${_praenora_deps_directory}/${_praenora_deps_header}" _praenora_deps_lines
        REGEX "^[ \t]*#[ \t]*include[ \t]+[<\"][^>\"]+[>\"]")
    foreach(_praenora_deps_line IN LISTS _praenora_deps_lines)
        string(REGEX REPLACE "^[^<\"]*[<\"]([^>\"]+)[>\"].*$" "\\1" _praenora_deps_included
            "${_praenora_deps_line}")
        _praenora_deps_header_directory(_praenora_deps_directory "${_praenora_deps_included}")
        if(_praenora_deps_directory STREQUAL "" OR
           _praenora_deps_included IN_LIST _praenora_deps_headers)
            continue()
        endif()
        if(NOT EXISTS "${_praenora_deps_directory}/${_praenora_deps_included}")
            message(FATAL_ERROR "${_praenora_deps_header} includes ${_praenora_deps_included}, "
                "which is not in the sources.")
        endif()
        list(APPEND _praenora_deps_headers "${_praenora_deps_included}")
        list(APPEND _praenora_deps_queue "${_praenora_deps_included}")
    endforeach()
endwhile()
list(LENGTH _praenora_deps_headers _praenora_deps_count)
message(STATUS "tensorstore: ${_praenora_deps_count} headers")

# Abseil decides from the compiler and the language standard whether some of its types are those of
# the standard library (the options with the value 2). As in its own installation, the installed
# header states what the library was compiled with, so that every consumer gets the same types.
set(_praenora_deps_options_header "absl/base/options.h")
_praenora_deps_header_directory(_praenora_deps_directory "${_praenora_deps_options_header}")
file(READ "${_praenora_deps_directory}/${_praenora_deps_options_header}" _praenora_deps_text)
string(REGEX MATCHALL "#define ABSL_OPTION_USE_STD_[A-Z_]+ 2" _praenora_deps_lines
    "${_praenora_deps_text}")
set(CMAKE_REQUIRED_INCLUDES "${_praenora_deps_directory}")
foreach(_praenora_deps_line IN LISTS _praenora_deps_lines)
    string(REGEX REPLACE "^#define ABSL_OPTION_USE_STD_([A-Z_]+) 2$" "\\1" _praenora_deps_name
        "${_praenora_deps_line}")
    check_cxx_source_compiles("#include \"absl/base/config.h\"
#ifndef ABSL_USES_STD_${_praenora_deps_name}
#error
#endif
int main() { return 0; }" PRAENORA_DEPS_ABSL_USES_STD_${_praenora_deps_name})
    set(_praenora_deps_value 0)
    if(PRAENORA_DEPS_ABSL_USES_STD_${_praenora_deps_name})
        set(_praenora_deps_value 1)
    endif()
    string(REPLACE "#define ABSL_OPTION_USE_STD_${_praenora_deps_name} 2"
        "#define ABSL_OPTION_USE_STD_${_praenora_deps_name} ${_praenora_deps_value}"
        _praenora_deps_text "${_praenora_deps_text}")
endforeach()
unset(CMAKE_REQUIRED_INCLUDES)
set(_praenora_deps_options_file "${CMAKE_BINARY_DIR}/praenora-deps/options.h")
file(CONFIGURE OUTPUT "${_praenora_deps_options_file}" CONTENT "${_praenora_deps_text}" @ONLY)

# 4. The installation.
foreach(_praenora_deps_header IN LISTS _praenora_deps_headers)
    if(NOT _praenora_deps_header STREQUAL _praenora_deps_options_header)
        _praenora_deps_header_directory(_praenora_deps_directory "${_praenora_deps_header}")
        get_filename_component(_praenora_deps_parent "${_praenora_deps_header}" DIRECTORY)
        install(FILES "${_praenora_deps_directory}/${_praenora_deps_header}"
            DESTINATION "include/${_praenora_deps_parent}")
    endif()
endforeach()
install(FILES "${_praenora_deps_options_file}" DESTINATION include/absl/base)
install(TARGETS praenora_deps_tensorstore praenora_deps_tensorstore_drivers
    ARCHIVE DESTINATION lib)

set(PRAENORA_DEPS_TENSORSTORE_LINK_ITEMS "${_praenora_deps_link_items}")
set(PRAENORA_DEPS_TENSORSTORE_DEFINITIONS "${_praenora_deps_compile_definitions}")
set(PRAENORA_DEPS_TENSORSTORE_OPTIONS "${_praenora_deps_compile_options}")
set(PRAENORA_DEPS_TENSORSTORE_JSON_VERSION "${PRAENORA_DEPS_nlohmann-json_VERSION}")
foreach(_praenora_deps_name IN ITEMS tensorstore tensorstore_drivers)
    set(PRAENORA_DEPS_FILE_${_praenora_deps_name}
        "${CMAKE_STATIC_LIBRARY_PREFIX}${_praenora_deps_name}${CMAKE_STATIC_LIBRARY_SUFFIX}")
endforeach()
set(_praenora_deps_package_dir "${CMAKE_BINARY_DIR}/praenora-deps/tensorstore")
configure_file("${PRAENORA_DEPS_TENSORSTORE_MODULE_DIR}/tensorstoreConfig.cmake.in"
    "${_praenora_deps_package_dir}/tensorstoreConfig.cmake" @ONLY)
# TensorStore promises no compatibility between its 0.x versions.
write_basic_package_version_file("${_praenora_deps_package_dir}/tensorstoreConfigVersion.cmake"
    VERSION "${PRAENORA_DEPS_tensorstore_VERSION}"
    COMPATIBILITY ExactVersion)
install(FILES
    "${_praenora_deps_package_dir}/tensorstoreConfig.cmake"
    "${_praenora_deps_package_dir}/tensorstoreConfigVersion.cmake"
    DESTINATION lib/cmake/tensorstore)
