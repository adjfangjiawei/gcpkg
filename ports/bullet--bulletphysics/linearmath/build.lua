-- bullet-linearmath 3.25 -- atomic Bullet3 LinearMath component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "bullet--bulletphysics/linearmath",
    version = "3.25",
    license = "Zlib",
    homepage = "https://pybullet.org",
    description = "Bullet3 atomic LinearMath library (btVector3, btQuaternion, btMatrix3x3, btTransform, zero deps)",
    source = {
        url = "https://codeload.github.com/bulletphysics/bullet3/tar.gz/refs/tags/3.25",
        strip = 1,
    },
    dependencies = {  },
    pre_build = function(ctx)
        -- Patch src/CMakeLists.txt to build ONLY LinearMath (skipping unrelated physics modules)
        local p = util.join(ctx.src, "src", "CMakeLists.txt")
        local txt = fs.read(p) or ""
        txt = txt:gsub("SUBDIRS%(%s*BulletInverseDynamics.-Bullet3Common%)", "SUBDIRS(LinearMath)")
        fs.write(p, txt)
    end,
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "Bullet3Common", "BulletCollision", "BulletDynamics", "BulletSoftBody", "BulletInverseDynamics" }) do
            for _, ext in ipairs({ ".a", ".so" }) do
                fs.rm(util.join(ctx.prefix, "lib", "lib" .. other .. ext))
            end
            fs.rm(util.join(ctx.prefix, "include", "bullet", other))
        end
    end,
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/bullet" },
        libdirs = { "@LIBDIR@" },
        libs = { "LinearMath" },
        binaries = {},
    },
}
