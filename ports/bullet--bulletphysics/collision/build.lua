-- bullet--bulletphysics/collision 3.25 -- atomic Bullet3 BulletCollision component port.
-- Compiles ONLY src/BulletCollision linking store-managed LinearMath (zero duplicate compilation).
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
        local lm = assert(ctx.dep("bullet--bulletphysics/linearmath"), "linearmath dep missing")
        local cm = table.concat({
            "cmake_minimum_required(VERSION 3.16)",
            "project(BulletCollision LANGUAGES C CXX)",
            "set(CMAKE_POSITION_INDEPENDENT_CODE ON)",
            "set(BULLET_VERSION 3.25)",
            "set(BULLET_PHYSICS_SOURCE_DIR \"${CMAKE_CURRENT_SOURCE_DIR}\")",
            "set(INSTALL_LIBS ON)",
            "set(INCLUDE_INSTALL_DIR include/bullet)",
            "add_library(LinearMath UNKNOWN IMPORTED)",
            "find_library(LM_LIB NAMES LinearMath PATHS \"" .. lm.prefix .. "/lib\" NO_DEFAULT_PATH REQUIRED)",
            "set_target_properties(LinearMath PROPERTIES IMPORTED_LOCATION \"${LM_LIB}\" INTERFACE_INCLUDE_DIRECTORIES \"" .. lm.prefix .. "/include/bullet\")",
            "add_subdirectory(src/BulletCollision)",
            "install(FILES src/btBulletCollisionCommon.h DESTINATION include/bullet)",
            "",
        }, "\n")
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cm)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/bullet" },
        libdirs = { "@LIBDIR@" },
        libs = { "BulletCollision" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
