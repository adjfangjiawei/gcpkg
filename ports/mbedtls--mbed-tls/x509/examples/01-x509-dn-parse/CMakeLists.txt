cmake_minimum_required(VERSION 3.16)
project(mbedtls_x509_demo LANGUAGES C)
set(CMAKE_C_STANDARD 99)
set(CMAKE_C_STANDARD_REQUIRED ON)

find_package(MbedTLS_x509 CONFIG REQUIRED)

add_executable(mbedtls_x509_demo src/main.c)
target_link_libraries(mbedtls_x509_demo PRIVATE MbedTLS::mbedx509)
