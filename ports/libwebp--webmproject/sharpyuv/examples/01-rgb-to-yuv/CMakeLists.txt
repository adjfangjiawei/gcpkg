cmake_minimum_required(VERSION 3.16)
project(libwebp_sharpyuv_demo LANGUAGES C)

find_package(WebP_sharpyuv CONFIG REQUIRED)

add_executable(libwebp_sharpyuv_demo src/main.c)
target_link_libraries(libwebp_sharpyuv_demo PRIVATE WebP::sharpyuv)
