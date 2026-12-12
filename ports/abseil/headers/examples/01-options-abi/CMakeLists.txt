cmake_minimum_required(VERSION 3.16)
project(abseil_headers_demo LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(absl_headers CONFIG REQUIRED)

add_executable(abseil_headers_demo src/main.cpp)
target_link_libraries(abseil_headers_demo PRIVATE absl::headers)
