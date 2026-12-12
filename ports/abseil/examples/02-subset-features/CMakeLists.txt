cmake_minimum_required(VERSION 3.16)
project(abseil_subset_features LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(absl CONFIG REQUIRED)

add_executable(abseil_subset_features src/main.cpp)
target_link_libraries(abseil_subset_features PRIVATE absl::strings absl::cord absl::flat_hash_map absl::statusor)
