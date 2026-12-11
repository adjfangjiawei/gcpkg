-- bullet-3common 3.25 -- atomic Bullet3 Bullet3Common component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "bullet--bulletphysics/3common",
    version = "3.25",
    license = "Zlib",
    homepage = "https://pybullet.org",
    description = "Bullet3 atomic Bullet3Common SIMD math and aligned allocator library",
    source = {
        url = "https://codeload.github.com/bulletphysics/bullet3/tar.gz/refs/tags/3.25",
        strip = 1,
    },
    dependencies = {  },
    pre_build = function(ctx)
        -- Patch src/CMakeLists.txt to build ONLY Bullet3Common (skipping unrelated physics modules)
        local p = util.join(ctx.src, "src", "CMakeLists.txt")
        local txt = fs.read(p) or ""
        txt = txt:gsub("SUBDIRS%(%s*BulletInverseDynamics.-Bullet3Common%)", "SUBDIRS(Bullet3Common)")
        fs.write(p, txt)
    end,
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "LinearMath", "BulletCollision", "BulletDynamics", "BulletSoftBody", "BulletInverseDynamics" }) do
            for _, ext in ipairs({ ".a", ".so" }) do
                fs.rm(util.join(ctx.prefix, "lib", "lib" .. other .. ext))
            end
            fs.rm(util.join(ctx.prefix, "include", "bullet", other))
        end
    end,
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/bullet" },
        libdirs = { "@LIBDIR@" },
        libs = { "Bullet3Common" },
        binaries = {},
    },
}
