# The module bazel_to_cmake of TensorStore's CMake build, extended.
#
# TensorStore's CMakeLists.txt includes the module bazel_to_cmake and calls the macro of the same
# name, which runs a Python program that writes CMake code for TensorStore's Bazel files to
# <build>/build_rules.cmake, and includes that file. CMAKE_MODULE_PATH, which
# cmake/PraenoraDepsUpstreams.cmake passes to the build, makes it find this file first.
#
# This file includes TensorStore's module and defines the macro anew. The new macro calls
# TensorStore's with two more arguments: the targets to build
# (PRAENORA_DEPS_TENSORSTORE_TARGETS), and another name for the file that the program writes. It
# puts a file at <build>/build_rules.cmake that includes PraenoraDepsTensorstoreRules.cmake, which
# adjusts the generated code, supplies the sources of the dependencies and includes the code.
#
# Afterwards these exist:
#   PRAENORA_DEPS_TENSORSTORE_MODULE_DIR   this directory
#   PRAENORA_DEPS_TENSORSTORE_RULES        the generated code of TensorStore itself

include_guard(GLOBAL)

set(PRAENORA_DEPS_TENSORSTORE_MODULE_DIR "${CMAKE_CURRENT_LIST_DIR}")
set(PRAENORA_DEPS_TENSORSTORE_RULES "${CMAKE_BINARY_DIR}/tensorstore_build_rules.cmake")

# Python writes no __pycache__ directories into the submodule.
set(ENV{PYTHONDONTWRITEBYTECODE} 1)

include("${CMAKE_CURRENT_SOURCE_DIR}/tools/cmake/bazel_to_cmake.cmake")

# When a macro is defined again, CMake keeps the previous one under its name with a leading "_".
macro(bazel_to_cmake)
    if(NOT COMMAND _bazel_to_cmake OR NOT PRAENORA_DEPS_TENSORSTORE_TARGETS)
        message(FATAL_ERROR "TensorStore's module bazel_to_cmake defines no macro bazel_to_cmake, "
            "or PRAENORA_DEPS_TENSORSTORE_TARGETS is empty.")
    endif()
    list(TRANSFORM PRAENORA_DEPS_TENSORSTORE_TARGETS PREPEND "--target="
        OUTPUT_VARIABLE _praenora_deps_target_arguments)
    file(CONFIGURE OUTPUT "${CMAKE_BINARY_DIR}/build_rules.cmake" @ONLY CONTENT
        "include(\"@PRAENORA_DEPS_TENSORSTORE_MODULE_DIR@/PraenoraDepsTensorstoreRules.cmake\")\n")
    _bazel_to_cmake(${ARGN} --build-rules-output "${PRAENORA_DEPS_TENSORSTORE_RULES}"
        ${_praenora_deps_target_arguments})
endmacro()
