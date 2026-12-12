cmake_minimum_required(VERSION 3.16)
project(libwebp_demux_demo LANGUAGES C)

find_package(WebP_demux CONFIG REQUIRED)

add_executable(libwebp_demux_demo src/main.c)
target_link_libraries(libwebp_demux_demo PRIVATE WebP::webpdemux)
