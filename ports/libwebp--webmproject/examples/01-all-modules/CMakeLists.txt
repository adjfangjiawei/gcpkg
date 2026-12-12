cmake_minimum_required(VERSION 3.16)
project(libwebp_all_modules_demo LANGUAGES C)

find_package(WebP CONFIG REQUIRED)

add_executable(libwebp_all_modules_demo src/main.c)
target_link_libraries(libwebp_all_modules_demo PRIVATE WebP::sharpyuv WebP::webp WebP::webpdemux WebP::libwebpmux)
