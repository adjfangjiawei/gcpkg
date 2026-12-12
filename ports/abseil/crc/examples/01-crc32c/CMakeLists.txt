cmake_minimum_required(VERSION 3.16)
project(abseil_crc_demo LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(absl_crc CONFIG REQUIRED)

add_executable(abseil_crc_demo src/main.cpp)
target_link_libraries(abseil_crc_demo PRIVATE absl::crc32c)
