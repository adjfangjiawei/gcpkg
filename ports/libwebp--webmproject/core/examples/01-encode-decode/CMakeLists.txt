cmake_minimum_required(VERSION 3.16)
project(libwebp_core_demo LANGUAGES C)

find_package(WebP_core CONFIG REQUIRED)

add_executable(libwebp_core_demo src/main.c)
target_link_libraries(libwebp_core_demo PRIVATE WebP::webp)
