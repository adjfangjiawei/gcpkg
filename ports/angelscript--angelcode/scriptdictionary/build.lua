-- angelscript-scriptdictionary 2.37.0 -- atomic AngelScript add-on library (scriptdictionary).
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
        local as = assert(ctx.dep("angelscript"), "gcpkg: angelscript-scriptdictionary requires angelscript")
        local extraIncs = { as.prefix .. "/include" }
        local extraLibs = {}
        local d_angelscript_scriptarray = assert(ctx.dep("angelscript-scriptarray"), "missing angelscript-scriptarray")
        extraIncs[#extraIncs + 1] = d_angelscript_scriptarray.prefix .. "/include"
        extraLibs[#extraLibs + 1] = d_angelscript_scriptarray.prefix .. "/lib"

        local incStr = ""
        for _, p in ipairs(extraIncs) do
            incStr = incStr .. '  "$<BUILD_INTERFACE:' .. p .. '>"\n'
        end
        local cmake = [[
cmake_minimum_required(VERSION 3.16)
project(angelscript_scriptdictionary LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
file(GLOB ADDON_SRCS "add_on/scriptdictionary/*.cpp")
file(GLOB ADDON_HDRS "add_on/scriptdictionary/*.h")
add_library(angelscript_scriptdictionary ${ADDON_SRCS})
target_include_directories(angelscript_scriptdictionary PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/add_on/scriptdictionary>"
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/add_on>"
]] .. incStr .. [[  "$<INSTALL_INTERFACE:include>"
  "$<INSTALL_INTERFACE:include/angelscript/scriptdictionary>"
)
install(TARGETS angelscript_scriptdictionary ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES ${ADDON_HDRS} DESTINATION include/angelscript/scriptdictionary)
install(FILES ${ADDON_HDRS} DESTINATION include/scriptdictionary)
]]
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/angelscript/scriptdictionary", "@PREFIX@/include/scriptdictionary" },
        libdirs = { "@LIBDIR@" },
        libs = { "angelscript_scriptdictionary" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
