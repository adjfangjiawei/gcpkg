cmake_minimum_required(VERSION 3.20)
project(tls_cipher_auditor LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(curl_vtls_cipher_suite CONFIG REQUIRED)
add_executable(tls-cipher-auditor src/main.cpp)
target_link_libraries(tls-cipher-auditor PRIVATE CURL::vtls_cipher_suite)
