cmake_minimum_required(VERSION 3.16)
project(libevent_pthreads_demo LANGUAGES C)

find_package(Libevent_pthreads CONFIG REQUIRED)

add_executable(libevent_pthreads_demo src/main.c)
target_link_libraries(libevent_pthreads_demo PRIVATE libevent::pthreads)
