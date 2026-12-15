cmake_minimum_required(VERSION 3.20)
project(egress_route_debugger LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(curl_noproxy CONFIG REQUIRED)
add_executable(egress-route-debugger src/main.cpp)
target_link_libraries(egress-route-debugger PRIVATE CURL::noproxy)
