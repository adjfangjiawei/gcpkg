-- bullet--bulletphysics/collision 3.25 -- atomic Bullet3 BulletCollision component port.
-- Compiles ONLY src/BulletCollision linking store-managed LinearMath (zero duplicate compilation).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "bullet--bulletphysics/collision",
    version = "3.25",
    license = "Zlib",
    homepage = "https://pybullet.org",
    description = "Bullet3 atomic BulletCollision broadphase/narrowphase collision detection library",
    source = {
        url = "https://codeload.github.com/bulletphysics/bullet3/tar.gz/refs/tags/3.25",
        strip = 1,
    },
    dependencies = { "bullet--bulletphysics/linearmath" },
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
