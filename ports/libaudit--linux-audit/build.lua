-- libaudit 3.1.5 -- gcpkg port definition.
-- Linux audit userspace; tag archive needs autoreconf.

local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

return recipe.autotools {
    name = "libaudit--linux-audit",
    version = "3.1.5",
    license = "LGPL-2.1/GPL-2.0",
    homepage = "https://github.com/linux-audit/audit-userspace",
    description = "Linux audit userspace library",
    source = {
        url = "https://codeload.github.com/linux-audit/audit-userspace/tar.gz/refs/tags/v3.1.5",
        sha256 = "5b7b316baca9f5bd7fa860fecdc3915c919fd66f39950b33e203aefc43e0f4ef",
        strip = 1,
    },
    dependencies = {},
    autotools = {
        args = {},
    },
    pre_build = function(ctx)
        if not fs.isfile(ctx.src .. '/configure') then
            ctx.exec({ 'autoreconf', '-fi' }, { cwd = ctx.src, log = ctx.log })
        end
        -- Build only the atomic libraries (common, libaudit, libauparse);
        -- upstream src/ CLI binaries have a duplicate symbol against static libauparse.a.
        local min = ctx.src .. '/Makefile.in'
        local text = fs.read(min)
        if text then
            local patched = text:gsub("SUBDIRS%s*=%s*common lib auparse[^\n]*\\\r?\n[^\n]*", "SUBDIRS = common lib auparse")
            patched = patched:gsub("(SUBDIRS%s*=%s*common lib auparse)\r?\n\tm4 docs rules", "%1")
            if patched ~= text then fs.write(min, patched) end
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
        "audit",
        "auparse",
      },
      binaries = {},
    },
}
