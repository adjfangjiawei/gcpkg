cmake_minimum_required(VERSION 3.16)
project(abseil_random_demo LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(absl_random CONFIG REQUIRED)

add_executable(abseil_random_demo src/main.cpp)
target_link_libraries(abseil_random_demo PRIVATE absl::random_random)
