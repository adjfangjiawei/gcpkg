cmake_minimum_required(VERSION 3.16)
project(abseil_debugging_demo LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(absl_debugging CONFIG REQUIRED)

add_executable(abseil_debugging_demo src/main.cpp)
target_link_libraries(abseil_debugging_demo PRIVATE absl::stacktrace absl::symbolize)
