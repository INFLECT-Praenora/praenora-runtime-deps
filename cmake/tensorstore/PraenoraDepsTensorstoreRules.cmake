# TensorStore's generated build with the dependencies from the submodules.
#
# Included in TensorStore's CMakeLists.txt, after its generator has run
# (cmake/tensorstore/bazel_to_cmake.cmake). It
# 1. adjusts the generated code, so that it asks for nothing that the selected targets do not use;
# 2. puts the sources of each dependency where the generated code expects them,
#    <build>/_deps/<package>-src, as links to the files of the submodule, together with the build
#    files that TensorStore supplies for the dependency;
# 3. includes the generated code, which defines the targets; and
# 4. includes PraenoraDepsTensorstorePackage.cmake, which makes the two archives and the package.
#
# The generated code calls FetchContent for each dependency. FETCHCONTENT_FULLY_DISCONNECTED makes
# it take the directories of step 2 as they are; it neither downloads nor runs the step that would
# add the build files, <build>/third_party/<package>-patch.cmake, so step 2 runs it.

include_guard(GLOBAL)

get_filename_component(PRAENORA_DEPS_REPOSITORY_DIR
    "${PRAENORA_DEPS_TENSORSTORE_MODULE_DIR}/../.." ABSOLUTE)
include("${PRAENORA_DEPS_REPOSITORY_DIR}/cmake/PraenoraDepsVersions.cmake")

# _praenora_deps_replace(<file> <regular expression> <replacement>): replaces every match and stops
# when there is none, because the generated code then differs from what the replacement is for.
function(_praenora_deps_replace file expression replacement)
    file(READ "${file}" text)
    if(NOT text MATCHES "${expression}")
        message(FATAL_ERROR "Nothing in ${file} matches '${expression}'. TensorStore's generated "
            "build has changed; adapt ${PRAENORA_DEPS_TENSORSTORE_MODULE_DIR}/"
            "PraenoraDepsTensorstoreRules.cmake to it.")
    endif()
    string(REGEX REPLACE "${expression}" "${replacement}" text "${text}")
    file(WRITE "${file}" "${text}")
endfunction()

# 1. Protocol buffer definitions, which only drivers outside the bundle use, are subdirectories of
# the generated code whatever the targets are, and need protobuf.
_praenora_deps_replace("${PRAENORA_DEPS_TENSORSTORE_RULES}"
    "add_subdirectory\\([^\n]*/_local_mirror/[^\n]*\n" "")
# The program patch is needed for dependencies that the bundle does not hold.
_praenora_deps_replace("${PRAENORA_DEPS_TENSORSTORE_RULES}" "find_package\\(Patch REQUIRED\\)\n" "")
# Abseil's test helpers need GoogleTest.
_praenora_deps_replace("${CMAKE_BINARY_DIR}/third_party/absl-proxy-CMakeLists.txt"
    "set\\(ABSL_BUILD_TEST_HELPERS \"ON\"\\)" "set(ABSL_BUILD_TEST_HELPERS \"OFF\")")
# riegeli: the selected targets, in place of all but one.
list(TRANSFORM PRAENORA_DEPS_RIEGELI_TARGETS PREPEND "--target="
    OUTPUT_VARIABLE _praenora_deps_riegeli_arguments)
list(JOIN _praenora_deps_riegeli_arguments "\n        " _praenora_deps_riegeli_arguments)
_praenora_deps_replace("${CMAKE_BINARY_DIR}/third_party/riegeli-proxy-CMakeLists.txt"
    "--exclude-target=[^\n]*" "${_praenora_deps_riegeli_arguments}")

# _praenora_deps_supply_sources(<component> <package>): step 2 for one dependency.
#
# The links are symbolic, and hard on Windows, where symbolic links need a privilege. A file that
# the patch step writes is not made a link, because writing to it would change the submodule; so
# the step may write only the files named here.
function(_praenora_deps_supply_sources component package)
    set(source "${PRAENORA_DEPS_REPOSITORY_DIR}/external/${component}")
    string(TOLOWER "${package}" directory)
    set(directory "${CMAKE_BINARY_DIR}/_deps/${directory}-src")
    set(patch "${CMAKE_BINARY_DIR}/third_party/${package}-patch.cmake")

    set(written "")
    file(STRINGS "${patch}" commands REGEX "execute_process")
    foreach(command IN LISTS commands)
        if(NOT command MATCHES
           "-E copy .* (CMakeLists\\.txt|BUILD\\.bazel|orig_CMakeLists\\.cmake) COMMAND_ERROR")
            message(FATAL_ERROR "${patch} does more than supply build files:\n  ${command}\n"
                "Adapt ${CMAKE_CURRENT_FUNCTION_LIST_FILE} to it.")
        endif()
        list(APPEND written "${CMAKE_MATCH_1}")
    endforeach()

    set(kind SYMBOLIC)
    if(CMAKE_HOST_WIN32)
        set(kind "")
    endif()
    file(REMOVE_RECURSE "${directory}")
    file(GLOB_RECURSE files LIST_DIRECTORIES false RELATIVE "${source}" "${source}/*")
    list(FILTER files EXCLUDE REGEX "^\\.git|(^|/)tests?/")
    list(REMOVE_ITEM files ${written})
    # The dependency's own submodules, such as snappy's GoogleTest, are in its working tree when the
    # submodules were fetched recursively. The archives that TensorStore names do not hold them, and
    # the generator would evaluate their Bazel files and stop at repositories that TensorStore does
    # not define for the dependency, such as com_google_absl.
    if(EXISTS "${source}/.gitmodules")
        file(STRINGS "${source}/.gitmodules" paths REGEX "^[ \t]*path[ \t]*=")
        foreach(path IN LISTS paths)
            string(REGEX REPLACE "^[^=]*=[ \t]*" "" path "${path}")
            string(REGEX REPLACE "([][+.*^$?()|\\])" "\\\\\\1" path "${path}")
            list(FILTER files EXCLUDE REGEX "^${path}/")
        endforeach()
    endif()
    foreach(file IN LISTS files)
        get_filename_component(parent "${directory}/${file}" DIRECTORY)
        file(MAKE_DIRECTORY "${parent}")
        file(CREATE_LINK "${source}/${file}" "${directory}/${file}" ${kind})
    endforeach()
    # The patch step keeps the dependency's own CMakeLists.txt under this name.
    if("orig_CMakeLists.cmake" IN_LIST written)
        file(CREATE_LINK "${source}/CMakeLists.txt" "${directory}/orig_CMakeLists.cmake" ${kind})
    endif()
    execute_process(COMMAND "${CMAKE_COMMAND}" -P "${patch}"
        WORKING_DIRECTORY "${directory}"
        COMMAND_ERROR_IS_FATAL ANY)

    # Another commit of the submodule may have other files. Its HEAD changes with the commit.
    set(git_dir "${source}/.git")
    if(EXISTS "${git_dir}" AND NOT IS_DIRECTORY "${git_dir}")
        file(STRINGS "${git_dir}" git_dir REGEX "^gitdir: " LIMIT_COUNT 1)
        string(REGEX REPLACE "^gitdir: " "" git_dir "${git_dir}")
        get_filename_component(git_dir "${git_dir}" ABSOLUTE BASE_DIR "${source}")
    endif()
    if(EXISTS "${git_dir}/HEAD")
        set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${git_dir}/HEAD")
    endif()
endfunction()

# 2. nlohmann/json is found as a package.
foreach(_praenora_deps_pin IN LISTS PRAENORA_DEPS_TENSORSTORE_PINS)
    string(REPLACE "|" ";" _praenora_deps_pin "${_praenora_deps_pin}")
    list(GET _praenora_deps_pin 0 _praenora_deps_component)
    list(GET _praenora_deps_pin 1 _praenora_deps_package)
    if(_praenora_deps_component IN_LIST PRAENORA_DEPS_TENSORSTORE_DEPENDENCIES)
        _praenora_deps_supply_sources("${_praenora_deps_component}" "${_praenora_deps_package}")
    endif()
endforeach()

# 3. and 4.
include("${PRAENORA_DEPS_TENSORSTORE_RULES}")
include("${PRAENORA_DEPS_TENSORSTORE_MODULE_DIR}/PraenoraDepsTensorstorePackage.cmake")
