cmake_minimum_required(VERSION 3.20)
project(timescale_timer LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(curl_splay CONFIG REQUIRED)
find_package(curl_timeval CONFIG REQUIRED)
find_package(nlohmann_json CONFIG REQUIRED)
find_package(fmtFormat CONFIG REQUIRED)

add_executable(timescale-timer src/timer.cpp src/main.cpp)
target_link_libraries(timescale-timer PRIVATE
  CURL::splay
  CURL::timeval
  nlohmann_json::nlohmann_json
  fmt::format
)
if(MSVC)
  target_compile_options(timescale-timer PRIVATE /W4)
else()
  target_compile_options(timescale-timer PRIVATE -Wall -Wextra)
endif()
