cmake_minimum_required(VERSION 3.16)
project(abseil_container_demo LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(absl_container CONFIG REQUIRED)

add_executable(abseil_container_demo src/main.cpp)
target_link_libraries(abseil_container_demo PRIVATE absl::flat_hash_map absl::btree)
