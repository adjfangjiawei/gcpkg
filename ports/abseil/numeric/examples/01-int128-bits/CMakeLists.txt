cmake_minimum_required(VERSION 3.16)
project(abseil_numeric_demo LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(absl_numeric CONFIG REQUIRED)

add_executable(abseil_numeric_demo src/main.cpp)
target_link_libraries(abseil_numeric_demo PRIVATE absl::int128 absl::bits)
