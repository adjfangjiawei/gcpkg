-- bullet-softbody 3.25 -- atomic Bullet3 BulletSoftBody component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    pre_build = function(ctx)
        -- Patch src/CMakeLists.txt to build ONLY LinearMath BulletCollision BulletDynamics BulletSoftBody (skipping unrelated physics modules)
        local p = util.join(ctx.src, "src", "CMakeLists.txt")
        local txt = fs.read(p) or ""
        txt = txt:gsub("SUBDIRS%(%s*BulletInverseDynamics.-Bullet3Common%)", "SUBDIRS(LinearMath BulletCollision BulletDynamics BulletSoftBody)")
        fs.write(p, txt)
    end,
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "LinearMath", "Bullet3Common", "BulletCollision", "BulletDynamics", "BulletInverseDynamics" }) do
            for _, ext in ipairs({ ".a", ".so" }) do
                fs.rm(util.join(ctx.prefix, "lib", "lib" .. other .. ext))
            end
            fs.rm(util.join(ctx.prefix, "include", "bullet", other))
        end
    end,
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/bullet" },
        libdirs = { "@LIBDIR@" },
        libs = { "BulletSoftBody" },
        binaries = {},
    },
}
