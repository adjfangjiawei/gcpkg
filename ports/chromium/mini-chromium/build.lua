-- mini-chromium -- Chromium official standalone base/ library (logging, files, strings, numerics, scoped_generic).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "chromium/mini-chromium",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://chromium.googlesource.com/chromium/mini_chromium",
    description = "Chromium standalone mini_chromium base library (logging, files, strings, numerics, threads)",
    source = {
        url = "https://chromium.googlesource.com/chromium/mini_chromium/+archive/refs/heads/main.tar.gz",
        strip = 0,
    },
    dependencies = {},
    pre_build = function(ctx)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), [[
cmake_minimum_required(VERSION 3.16)
project(mini_chromium LANGUAGES C CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
set(MINI_SRCS
  base/debug/alias.cc
  base/files/file_path.cc
  base/files/scoped_file.cc
  base/logging.cc
  base/posix/safe_strerror.cc
  base/process/memory.cc
  base/rand_util.cc
  base/strings/string_number_conversions.cc
  base/strings/stringprintf.cc
  base/strings/utf_string_conversion_utils.cc
  base/strings/utf_string_conversions.cc
  base/synchronization/lock.cc
  base/synchronization/lock_impl_posix.cc
  base/third_party/icu/icu_utf.cc
  base/threading/thread_local_storage.cc
  base/threading/thread_local_storage_posix.cc
)
set(EXISTING_SRCS)
foreach(s ${MINI_SRCS})
  if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/${s}")
    list(APPEND EXISTING_SRCS "${s}")
  endif()
endforeach()
add_library(mini_chromium_base ${EXISTING_SRCS})
target_include_directories(mini_chromium_base PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>"
  "$<INSTALL_INTERFACE:include>")
target_link_libraries(mini_chromium_base PUBLIC pthread)
install(TARGETS mini_chromium_base ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(DIRECTORY base build DESTINATION include FILES_MATCHING PATTERN "*.h")
]])
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "mini_chromium_base" },
        link_flags = { "-lpthread" },
        binaries = {},
    },
}
