-- systemd: libsystemd/libudev and the system/service manager
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.meson {
    pre_build = function(ctx)
        -- Work around a Clang 23 ICE in CodeGenModule::ConstructAttributeList
        -- triggered by `_sd_const_` on variadic `sd_id128_in_set_sentinel`.
        local hdr = util.join(ctx.src, "src", "systemd", "sd-id128.h")
        local txt = fs.read(hdr)
        if txt and txt:find("_sd_const_ static __inline__ int sd_id128_in_set_sentinel", 1, true) then
            txt = txt:gsub("_sd_const_ static __inline__ int sd_id128_in_set_sentinel",
                           "static __inline__ int sd_id128_in_set_sentinel", 1)
            fs.write(hdr, txt)
        end
    end,
    meson = {
        options = function(ctx)
            return {
                rootprefix = ctx.prefix,
                rootlibdir = ctx.prefix .. '/lib',
                ["sysvinit-path"] = ctx.prefix .. '/etc/init.d',
                ["sysvrcnd-path"] = ctx.prefix .. '/etc/rc.d',
                ["rc-local"] = ctx.prefix .. '/etc/rc.local',
            }
        end,
        auto_features = "disabled",
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "systemd", "udev" },
      binaries = { "@PREFIX@/bin" }
    },
}
