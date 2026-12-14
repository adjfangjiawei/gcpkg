-- skcms -- Skia/Chromium standalone ICC color profile and pixel transformation library (zero deps).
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
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
