# A small QNX message-passing service and its tests, for qnx-hvf ctest --hang:
# test_reload hangs, and qnx-hvf shows where each thread waits.
cmake_minimum_required(VERSION 3.16)
project(config_service C)
enable_testing()
find_package(Threads REQUIRED)
add_library(config config.c)
target_link_libraries(config Threads::Threads)
foreach(t test_level test_reload)
  add_executable(${t} ${t}.c)
  target_link_libraries(${t} config)
  add_test(NAME ${t} COMMAND ${t})
endforeach()
