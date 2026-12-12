cmake_minimum_required(VERSION 3.16)
project(abseil_time_demo LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(absl_time CONFIG REQUIRED)

add_executable(abseil_time_demo src/main.cpp)
target_link_libraries(abseil_time_demo PRIVATE absl::time)
