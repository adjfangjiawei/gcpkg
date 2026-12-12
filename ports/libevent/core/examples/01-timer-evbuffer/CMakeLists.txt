cmake_minimum_required(VERSION 3.16)
project(libevent_core_demo LANGUAGES C)

find_package(Libevent_core CONFIG REQUIRED)

add_executable(libevent_core_demo src/main.c)
target_link_libraries(libevent_core_demo PRIVATE libevent::core)
