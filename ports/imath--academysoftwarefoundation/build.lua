-- Imath 3.1.12 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

return recipe.cmake {
    name = "imath--academysoftwarefoundation",
    version = "3.1.12",
    license = "BSD-3-Clause",
    homepage = "https://imath.readthedocs.io",
    description = "C++ and Python library of 2D and 3D vector, matrix, and half-float math operations",
    source = { url = "https://codeload.github.com/AcademySoftwareFoundation/Imath/tar.gz/refs/tags/v3.1.12", strip = 1 },
    dependencies = {},
    cmake = { defines = {} },
    post_install = function(ctx)
        local libdir = ctx.prefix .. "/lib"
        if fs.isfile(libdir .. "/libImath-3_1.a") and not fs.isfile(libdir .. "/libImath.a") then
            ctx.exec({ "ln", "-sf", "libImath-3_1.a", libdir .. "/libImath.a" }, { log = ctx.log })
        end
        if fs.isfile(libdir .. "/libImath-3_1.so") and not fs.isfile(libdir .. "/libImath.so") then
            ctx.exec({ "ln", "-sf", "libImath-3_1.so", libdir .. "/libImath.so" }, { log = ctx.log })
        end
    end,
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/Imath" },
        libdirs = { "@LIBDIR@" },
        libs = { "Imath" },
        binaries = {},
    },
}
