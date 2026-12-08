# Tests that hang in different ways, and tests that do not, for
# tests/kinds/run.sh. Each source says in its comments what qnx-hvf ctest
# --hang must print for it ("expect:", "expect-not:", "passes") and marks
# with "stuck" each line a thread must be shown waiting at.
cmake_minimum_required(VERSION 3.16)
project(hang_kinds C)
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
