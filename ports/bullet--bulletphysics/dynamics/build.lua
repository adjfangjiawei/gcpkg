-- bullet-dynamics 3.25 -- atomic Bullet3 BulletDynamics component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "bullet--bulletphysics/dynamics",
    version = "3.25",
    license = "Zlib",
    homepage = "https://pybullet.org",
    description = "Bullet3 atomic BulletDynamics rigid-body solver and constraints library",
    source = {
        url = "https://codeload.github.com/bulletphysics/bullet3/tar.gz/refs/tags/3.25",
        strip = 1,
    },
    dependencies = { "bullet--bulletphysics/collision", "bullet--bulletphysics/linearmath" },
    pre_build = function(ctx)
        -- Patch src/CMakeLists.txt to build ONLY LinearMath BulletCollision BulletDynamics (skipping unrelated physics modules)
        local p = util.join(ctx.src, "src", "CMakeLists.txt")
        local txt = fs.read(p) or ""
        txt = txt:gsub("SUBDIRS%(%s*BulletInverseDynamics.-Bullet3Common%)", "SUBDIRS(LinearMath BulletCollision BulletDynamics)")
        fs.write(p, txt)
    end,
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "LinearMath", "Bullet3Common", "BulletCollision", "BulletSoftBody", "BulletInverseDynamics" }) do
            for _, ext in ipairs({ ".a", ".so" }) do
                fs.rm(util.join(ctx.prefix, "lib", "lib" .. other .. ext))
            end
            fs.rm(util.join(ctx.prefix, "include", "bullet", other))
        end
    end,
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/bullet" },
        libdirs = { "@LIBDIR@" },
        libs = { "BulletDynamics" },
        binaries = {},
    },
}
