cmake_minimum_required(VERSION 3.16)
project(libevent_extra_demo LANGUAGES C)

find_package(Libevent_extra CONFIG REQUIRED)

add_executable(libevent_extra_demo src/main.c)
target_link_libraries(libevent_extra_demo PRIVATE libevent::extra)
