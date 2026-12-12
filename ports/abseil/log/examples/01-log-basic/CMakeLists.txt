cmake_minimum_required(VERSION 3.16)
project(abseil_log_demo LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(absl_log CONFIG REQUIRED)

add_executable(abseil_log_demo src/main.cpp)
target_link_libraries(abseil_log_demo PRIVATE absl::log absl::log_initialize)
