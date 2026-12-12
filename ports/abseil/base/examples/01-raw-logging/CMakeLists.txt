cmake_minimum_required(VERSION 3.16)
project(abseil_base_demo LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(absl_base CONFIG REQUIRED)

add_executable(abseil_base_demo src/main.cpp)
target_link_libraries(abseil_base_demo PRIVATE absl::base absl::raw_logging_internal)
