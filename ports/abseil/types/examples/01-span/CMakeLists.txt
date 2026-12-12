cmake_minimum_required(VERSION 3.16)
project(abseil_types_demo LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(absl_types CONFIG REQUIRED)

add_executable(abseil_types_demo src/main.cpp)
target_link_libraries(abseil_types_demo PRIVATE absl::span absl::optional absl::variant)
