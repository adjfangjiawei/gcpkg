-- systemd: libsystemd/libudev and the system/service manager
-- gcpkg port definition.
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local _ch = ctx.use(ctx.mode_def.channel.provider)
                return (_ch.install or _ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            elseif ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
        end
        local recipe = ctx.use("plugins/recipe")
        local fs = ctx.fs
        local _spec = (function()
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
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
