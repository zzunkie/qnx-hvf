# CMake toolchain for QNX SDP 8.0 on aarch64le, used by `qnx-hvf cmake` inside
# the SDP container (qnxsdp-env.sh sourced).
#
# With -DQNX_HVF=<path to bin/qnx-hvf>, every test CMake knows about runs in the
# HVF guest through `qnx-hvf exec`, so `ctest` on the Mac drives the guest.
set(CMAKE_SYSTEM_NAME QNX)
set(CMAKE_SYSTEM_VERSION 8.0.0)
set(CMAKE_SYSTEM_PROCESSOR aarch64)

set(CMAKE_C_COMPILER qcc)
set(CMAKE_C_COMPILER_TARGET gcc_ntoaarch64le)
set(CMAKE_CXX_COMPILER q++)
set(CMAKE_CXX_COMPILER_TARGET gcc_ntoaarch64le_cxx)

set(CMAKE_FIND_ROOT_PATH $ENV{QNX_TARGET}/aarch64le $ENV{QNX_TARGET})
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)

if(QNX_HVF)
  set(CMAKE_CROSSCOMPILING_EMULATOR "${QNX_HVF};exec")
  # GoogleTest's test discovery runs the test program, which only the guest
  # can do: list the tests when ctest runs, on the Mac, not at build time.
  set(CMAKE_GTEST_DISCOVER_TESTS_DISCOVERY_MODE PRE_TEST)
endif()
