-- skcms -- Skia/Chromium standalone ICC color profile and pixel transformation library (zero deps).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "skcms--google",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.googlesource.com/skcms",
    description = "Skia/Chromium standalone ICC color profile parser and SIMD pixel transformer (zero deps)",
    source = {
        url = "https://skia.googlesource.com/skcms/+archive/refs/heads/main.tar.gz",
        strip = 0,
    },
    dependencies = {},
    pre_build = function(ctx)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), [[
cmake_minimum_required(VERSION 3.16)
project(skcms LANGUAGES C CXX)
set(CMAKE_CXX_STANDARD 17)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
set(SKCMS_SRCS skcms.cc src/skcms_TransformBaseline.cc)
set(FOUND_SRCS)
foreach(s ${SKCMS_SRCS})
  if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/${s}")
    list(APPEND FOUND_SRCS "${s}")
  endif()
endforeach()
add_library(skcms ${FOUND_SRCS})
target_compile_definitions(skcms PRIVATE SKCMS_DISABLE_HSW SKCMS_DISABLE_SKX)
target_include_directories(skcms PUBLIC "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>" "$<INSTALL_INTERFACE:include>")
install(TARGETS skcms ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES skcms.h DESTINATION include)
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/skcms_public.h")
  install(FILES skcms_public.h DESTINATION include)
endif()
]])
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "skcms" }, binaries = {} },
}
