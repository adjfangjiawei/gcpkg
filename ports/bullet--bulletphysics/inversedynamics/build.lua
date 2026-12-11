-- bullet--bulletphysics/inversedynamics 3.25 -- atomic Bullet3 BulletInverseDynamics component port.
-- Compiles ONLY src/BulletInverseDynamics linking store-managed LinearMath + Bullet3Common,
-- and installs all BulletInverseDynamics *.hpp headers (which upstream's "*.h" glob omits).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "bullet--bulletphysics/inversedynamics",
    version = "3.25",
    license = "Zlib",
    homepage = "https://pybullet.org",
    description = "Bullet3 atomic BulletInverseDynamics multi-body inverse dynamics library",
    source = {
        url = "https://codeload.github.com/bulletphysics/bullet3/tar.gz/refs/tags/3.25",
        strip = 1,
    },
    dependencies = { "bullet--bulletphysics/3common", "bullet--bulletphysics/linearmath" },
    pre_build = function(ctx)
        local lm = assert(ctx.dep("bullet--bulletphysics/linearmath"), "linearmath dep missing")
        local b3c = assert(ctx.dep("bullet--bulletphysics/3common"), "3common dep missing")
        local cm = table.concat({
            "cmake_minimum_required(VERSION 3.16)",
            "project(BulletInverseDynamics LANGUAGES C CXX)",
            "set(CMAKE_POSITION_INDEPENDENT_CODE ON)",
            "set(BULLET_VERSION 3.25)",
            "set(BULLET_PHYSICS_SOURCE_DIR \"${CMAKE_CURRENT_SOURCE_DIR}\")",
            "set(INSTALL_LIBS ON)",
            "set(INCLUDE_INSTALL_DIR include/bullet)",
            "add_library(LinearMath UNKNOWN IMPORTED)",
            "find_library(LM_LIB NAMES LinearMath PATHS \"" .. lm.prefix .. "/lib\" NO_DEFAULT_PATH REQUIRED)",
            "set_target_properties(LinearMath PROPERTIES IMPORTED_LOCATION \"${LM_LIB}\" INTERFACE_INCLUDE_DIRECTORIES \"" .. lm.prefix .. "/include/bullet\")",
            "add_library(Bullet3Common UNKNOWN IMPORTED)",
            "find_library(B3C_LIB NAMES Bullet3Common PATHS \"" .. b3c.prefix .. "/lib\" NO_DEFAULT_PATH REQUIRED)",
            "set_target_properties(Bullet3Common PROPERTIES IMPORTED_LOCATION \"${B3C_LIB}\" INTERFACE_INCLUDE_DIRECTORIES \"" .. b3c.prefix .. "/include/bullet\")",
            "add_subdirectory(src/BulletInverseDynamics)",
            "install(DIRECTORY src/BulletInverseDynamics DESTINATION include/bullet FILES_MATCHING PATTERN \"*.h\" PATTERN \"*.hpp\")",
            "",
        }, "\n")
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cm)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/bullet" },
        libdirs = { "@LIBDIR@" },
        libs = { "BulletInverseDynamics" },
        binaries = {},
    },
}
