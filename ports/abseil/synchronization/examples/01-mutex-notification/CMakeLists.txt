cmake_minimum_required(VERSION 3.16)
project(abseil_synchronization_demo LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(absl_synchronization CONFIG REQUIRED)

add_executable(abseil_synchronization_demo src/main.cpp)
target_link_libraries(abseil_synchronization_demo PRIVATE absl::synchronization)
