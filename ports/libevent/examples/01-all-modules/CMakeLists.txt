cmake_minimum_required(VERSION 3.16)
project(libevent_all_modules_demo LANGUAGES C)

find_package(Libevent CONFIG REQUIRED COMPONENTS core extra pthreads openssl)

add_executable(libevent_all_modules_demo src/main.c)
target_link_libraries(libevent_all_modules_demo PRIVATE libevent::core libevent::extra libevent::pthreads libevent::openssl)
