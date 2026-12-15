cmake_minimum_required(VERSION 3.20)
project(http_header_security_linter LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(curl_dynhds CONFIG REQUIRED)
add_executable(http-header-security-linter src/main.cpp)
target_link_libraries(http-header-security-linter PRIVATE CURL::dynhds)
