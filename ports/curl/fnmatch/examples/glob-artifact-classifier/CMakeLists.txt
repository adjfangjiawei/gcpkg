cmake_minimum_required(VERSION 3.20)
project(glob_artifact_classifier LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(curl_fnmatch CONFIG REQUIRED)
find_package(xxh64 CONFIG REQUIRED)
find_package(CLI11 CONFIG REQUIRED)
find_package(nlohmann_json CONFIG REQUIRED)
find_package(fmtFormat CONFIG REQUIRED)
find_package(tabulate CONFIG REQUIRED)

add_executable(glob-artifact-classifier src/main.cpp)
target_link_libraries(glob-artifact-classifier PRIVATE
  CURL::fnmatch
  xxHash::xxh64
  CLI11::CLI11
  nlohmann_json::nlohmann_json
  fmt::format
  tabulate::tabulate
)
if(MSVC)
  target_compile_options(glob-artifact-classifier PRIVATE /W4)
else()
  target_compile_options(glob-artifact-classifier PRIVATE -Wall -Wextra)
endif()
