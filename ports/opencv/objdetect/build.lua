-- opencv-objdetect 4.10.0 -- atomic OpenCV objdetect module port.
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
return recipe.cmake {
    cmake = {
        generator = "Ninja",
        defines = { CMAKE_INSTALL_LIBDIR = "lib" },
    },
    post_install = function(ctx)
        -- Prune lower-layer OpenCV module libraries/headers already owned by atomic dependency ports
        for _, m in ipairs({ "core", "flann", "imgproc", "features2d", "calib3d" }) do
            for _, ext in ipairs({ ".a", ".so" }) do
                fs.rm(util.join(ctx.prefix, "lib", "libopencv_" .. m .. ext))
            end
            fs.rm(util.join(ctx.prefix, "include", "opencv4", "opencv2", m))
            fs.rm(util.join(ctx.prefix, "include", "opencv4", "opencv2", m .. ".hpp"))
        end
    end,
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/opencv4" },
        libdirs = { "@LIBDIR@" },
        libs = { "opencv_objdetect" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
