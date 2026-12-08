# Tests that pass, with and without a priority inversion on the way, for
# tests/inversions/run.sh. Each source says in its comments what qnx-hvf
# ctest --inversions must print for it ("expect:", "expect-not:").
cmake_minimum_required(VERSION 3.16)
project(inversion_kinds C)
enable_testing()
find_package(Threads REQUIRED)
file(GLOB kinds RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} ${CMAKE_CURRENT_SOURCE_DIR}/*.c)
list(SORT kinds)
foreach(f ${kinds})
  get_filename_component(t ${f} NAME_WE)
  add_executable(${t} ${f})
  target_link_libraries(${t} Threads::Threads)
  add_test(NAME ${t} COMMAND ${t})
endforeach()
# A test can set its own limits through its environment, here a budget of
# 500 ms for priority inversions instead of the --inversions value.
set_tests_properties(i05_own_budget PROPERTIES ENVIRONMENT QNX_HVF_INVERSIONS=500)
