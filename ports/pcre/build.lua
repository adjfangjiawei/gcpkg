-- pcre 8.45 -- gcpkg port definition.
-- Legacy PCRE (complements the existing pcre2 port).

local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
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
