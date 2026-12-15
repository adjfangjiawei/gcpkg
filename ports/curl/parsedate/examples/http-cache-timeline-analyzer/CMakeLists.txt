cmake_minimum_required(VERSION 3.20)
project(http_cache_timeline_analyzer LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(curl_parsedate CONFIG REQUIRED)
add_executable(http-cache-timeline-analyzer src/main.cpp)
target_link_libraries(http-cache-timeline-analyzer PRIVATE CURL::parsedate)
