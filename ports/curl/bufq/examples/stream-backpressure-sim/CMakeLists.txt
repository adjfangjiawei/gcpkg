cmake_minimum_required(VERSION 3.20)
project(stream_backpressure_sim LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(curl_bufq CONFIG REQUIRED)
find_package(zlib_crc32 CONFIG REQUIRED)
find_package(Boost CONFIG REQUIRED COMPONENTS endian)
find_package(folly CONFIG REQUIRED)
find_package(CLI11 CONFIG REQUIRED)
find_package(nlohmann_json CONFIG REQUIRED)
find_package(fmtFormat CONFIG REQUIRED)
find_package(tabulate CONFIG REQUIRED)

add_executable(stream-backpressure-sim src/main.cpp)
target_link_libraries(stream-backpressure-sim PRIVATE
  CURL::bufq
  ZLIB::crc32
  Folly::folly
  CLI11::CLI11
  nlohmann_json::nlohmann_json
  fmt::format
  tabulate::tabulate
)
if(MSVC)
  target_compile_options(stream-backpressure-sim PRIVATE /W4)
else()
  target_compile_options(stream-backpressure-sim PRIVATE -Wall -Wextra)
endif()
