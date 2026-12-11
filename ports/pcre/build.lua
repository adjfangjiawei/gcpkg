-- pcre 8.45 -- gcpkg port definition.
-- Legacy PCRE (complements the existing pcre2 port).

local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "pcre",
    version = "8.45",
    license = "BSD-3-Clause",
    homepage = "https://www.pcre.org",
    description = "Legacy Perl-compatible regex library",
    source = {
        url = "https://sourceforge.net/projects/pcre/files/pcre/8.45/pcre-8.45.tar.gz/download",
        sha256 = "4e6ce03e0336e8b4a3d6c2b70b1c5e18590a5673a98186da90d4f33c23defc09",
        strip = 1,
    },
    dependencies = {},
    cmake = {
        defines = {},
        args = {},
    },
    pre_build = function(ctx)
        -- CMake >= 4.0 removed CMP0026 OLD policy; remove the legacy policy line.
        local cm = util.join(ctx.src, "CMakeLists.txt")
        local text = fs.read(cm)
        if text then
            local patched = text:gsub("CMAKE_POLICY%(%s*SET%s+CMP0026%s+OLD%s*%)", "# CMP0026 OLD removed for CMake 4+")
            if patched ~= text then fs.write(cm, patched) end
        end
    end,
    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "pcre",
      },
      binaries = {},
    },
}
