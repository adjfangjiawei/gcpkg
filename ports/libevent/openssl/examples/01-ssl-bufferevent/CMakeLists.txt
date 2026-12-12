cmake_minimum_required(VERSION 3.16)
project(libevent_openssl_demo LANGUAGES C)

find_package(Libevent_openssl CONFIG REQUIRED)

add_executable(libevent_openssl_demo src/main.c)
target_link_libraries(libevent_openssl_demo PRIVATE libevent::openssl)
