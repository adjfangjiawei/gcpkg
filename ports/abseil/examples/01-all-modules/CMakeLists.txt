cmake_minimum_required(VERSION 3.16)
project(abseil_all_modules LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(absl CONFIG REQUIRED)

add_executable(abseil_all_modules src/main.cpp)
target_link_libraries(abseil_all_modules PRIVATE absl::base absl::strings absl::str_format absl::cord absl::flat_hash_map absl::btree absl::status absl::statusor absl::flags absl::flags_parse absl::log absl::log_initialize absl::time absl::synchronization absl::random_random absl::crc32c absl::hash absl::int128)
