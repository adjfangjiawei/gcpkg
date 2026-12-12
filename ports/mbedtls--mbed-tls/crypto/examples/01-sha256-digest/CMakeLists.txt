cmake_minimum_required(VERSION 3.16)
project(mbedtls_crypto_demo LANGUAGES C)
set(CMAKE_C_STANDARD 99)
set(CMAKE_C_STANDARD_REQUIRED ON)

find_package(MbedTLS_crypto CONFIG REQUIRED)

add_executable(mbedtls_crypto_demo src/main.c)
target_link_libraries(mbedtls_crypto_demo PRIVATE MbedTLS::mbedcrypto)
