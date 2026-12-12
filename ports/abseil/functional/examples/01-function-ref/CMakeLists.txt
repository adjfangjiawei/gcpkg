cmake_minimum_required(VERSION 3.16)
project(abseil_functional_demo LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(absl_functional CONFIG REQUIRED)

add_executable(abseil_functional_demo src/main.cpp)
target_link_libraries(abseil_functional_demo PRIVATE absl::function_ref)
