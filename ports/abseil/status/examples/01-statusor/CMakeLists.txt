cmake_minimum_required(VERSION 3.16)
project(abseil_status_demo LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(absl_status CONFIG REQUIRED)

add_executable(abseil_status_demo src/main.cpp)
target_link_libraries(abseil_status_demo PRIVATE absl::status absl::statusor)
