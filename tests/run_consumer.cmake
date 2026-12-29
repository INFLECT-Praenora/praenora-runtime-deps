# bundle.consumer: cmake -DBUNDLE=<dir> -DVERSION=<v> -DSOURCE_DIR=<consumer> -DWORK_DIR=<dir>
#                        -DGENERATOR=<g> -DBUILD_TYPE=<t> -DC_COMPILER=<cc> -DCXX_COMPILER=<cxx>
#                        [-DOSX_ARCHITECTURES=<a>] [-DOSX_DEPLOYMENT_TARGET=<t>]
#                        -P run_consumer.cmake
#
# Configures and builds the consumer project (tests/consumer) in a fresh directory, with the
# bundle as its only CMAKE_PREFIX_PATH entry, then runs its programs. Those that write zarr arrays
# get an empty directory each. Each step's command and output are printed as they are produced, not
# after the step, so that they are known when a step hangs and CTest ends the test. The steps have
# no time limit of their own: execute_process(TIMEOUT) leaves the program running (CMake 3.31).

cmake_minimum_required(VERSION 3.24)

file(REMOVE_RECURSE "${WORK_DIR}")
file(MAKE_DIRECTORY "${WORK_DIR}")

string(REGEX MATCH "^[0-9]+\\.[0-9]+" requested_version "${VERSION}")
set(configure "${CMAKE_COMMAND}" -S "${SOURCE_DIR}" -B "${WORK_DIR}" -G "${GENERATOR}"
    "-DCMAKE_BUILD_TYPE=${BUILD_TYPE}"
    "-DCMAKE_C_COMPILER=${C_COMPILER}"
    "-DCMAKE_CXX_COMPILER=${CXX_COMPILER}"
    "-DCMAKE_PREFIX_PATH=${BUNDLE}"
    "-DPRAENORA_DEPS_REQUESTED_VERSION=${requested_version}")
if(OSX_ARCHITECTURES)
    list(APPEND configure "-DCMAKE_OSX_ARCHITECTURES=${OSX_ARCHITECTURES}")
endif()
if(OSX_DEPLOYMENT_TARGET)
    list(APPEND configure "-DCMAKE_OSX_DEPLOYMENT_TARGET=${OSX_DEPLOYMENT_TARGET}")
endif()

set(programs praenora_deps_consumer praenora_deps_zarr_consumer)
if(CMAKE_HOST_WIN32)
    set(exe ".exe")
else()
    set(exe "")
    list(APPEND programs praenora_deps_zarr_consumer_assertions)
endif()

foreach(step IN ITEMS configure build ${programs})
    if(step STREQUAL "build")
        set(command "${CMAKE_COMMAND}" --build "${WORK_DIR}")
    elseif(step STREQUAL "configure")
        set(command ${configure})
    else()
        set(command "${WORK_DIR}/${step}${exe}")
        if(step MATCHES "_zarr_")
            file(MAKE_DIRECTORY "${WORK_DIR}/data/${step}")
            list(APPEND command "${WORK_DIR}/data/${step}")
        endif()
    endif()
    list(JOIN command " " shown)
    message(STATUS "${step}: ${shown}")
    execute_process(COMMAND ${command} RESULT_VARIABLE result)
    if(NOT result EQUAL 0)
        message(FATAL_ERROR "FAILED: ${step} (${result})")
    endif()
endforeach()
