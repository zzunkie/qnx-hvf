# A QNX message-passing service and its test, for qnx-hvf ctest --hang:
# test_sample does not finish, and qnx-hvf shows the priority inversion.
cmake_minimum_required(VERSION 3.16)
project(sample_service C)
enable_testing()
find_package(Threads REQUIRED)
add_library(sample sample.c)
target_link_libraries(sample Threads::Threads)
add_executable(test_sample test_sample.c)
target_link_libraries(test_sample sample)
add_test(NAME test_sample COMMAND test_sample)
