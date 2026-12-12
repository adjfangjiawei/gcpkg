cmake_minimum_required(VERSION 3.16)
project(libwebp_mux_demo LANGUAGES C)

find_package(WebP_mux CONFIG REQUIRED)

add_executable(libwebp_mux_demo src/main.c)
target_link_libraries(libwebp_mux_demo PRIVATE WebP::libwebpmux)
