cmake_minimum_required(VERSION 3.16)
project(abseil_algorithm_demo LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(absl_algorithm CONFIG REQUIRED)

add_executable(abseil_algorithm_demo src/main.cpp)
target_link_libraries(abseil_algorithm_demo PRIVATE absl::algorithm_container)
