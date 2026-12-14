-- ftxui-component 5.0.0 -- atomic FTXUI component library.
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local _ch = ctx.use(ctx.mode_def.channel.provider)
                return (_ch.install or _ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            elseif ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
        end
        local recipe = ctx.use("plugins/recipe")
        local fs = ctx.fs
        local _spec = (function()
return recipe.cmake {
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
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
