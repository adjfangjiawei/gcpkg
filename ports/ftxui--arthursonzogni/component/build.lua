-- ftxui-component 5.0.0 -- atomic FTXUI component library.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "ftxui--arthursonzogni/component",
    version = "5.0.0",
    license = "MIT",
    homepage = "https://arthursonzogni.github.io/FTXUI/",
    description = "FTXUI atomic interactive terminal UI components library (depends on ftxui-dom)",
    source = {
        url = "https://codeload.github.com/ArthurSonzogni/FTXUI/tar.gz/refs/tags/v5.0.0",
        strip = 1,
    },
    dependencies = { "ftxui--arthursonzogni/dom", "ftxui--arthursonzogni/screen" },
    pre_build = function(ctx)
        local depIncs, depLibs = "", ""
        for _, dname in ipairs({ "ftxui-dom", "ftxui-screen" }) do
            local d = ctx.dep(dname)
            if d then
                depIncs = depIncs .. '  "$<BUILD_INTERFACE:' .. d.prefix .. '/include>"\n'
                local la = util.join(d.prefix, "lib", "lib" .. dname .. ".a")
                depLibs = depLibs .. ' "' .. (fs.isfile(la) and la or ("-l" .. dname)) .. '"'
            end
        end
        local cmake = [[
cmake_minimum_required(VERSION 3.16)
project(ftxui-component VERSION 5.0.0 LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
file(GLOB_RECURSE SRCS "src/ftxui/component/*.cpp")
list(FILTER SRCS EXCLUDE REGEX "_test\.cpp$|_fuzzer\.cpp$")
add_library(ftxui-component ${SRCS})
target_include_directories(ftxui-component PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>"
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/src>"
]] .. depIncs .. [[  "$<INSTALL_INTERFACE:include>")
]] .. (depLibs ~= "" and ("target_link_libraries(ftxui-component PUBLIC" .. depLibs .. " pthread)\n") or "target_link_libraries(ftxui-component PUBLIC pthread)\n") .. [[
install(TARGETS ftxui-component ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(DIRECTORY include/ftxui/component DESTINATION include/ftxui)
if("component" STREQUAL "screen" AND EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/include/ftxui/util")
  install(DIRECTORY include/ftxui/util DESTINATION include/ftxui)
endif()
]]
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "ftxui-component" },
        link_flags = { "-lpthread" },
        binaries = {},
    },
}
