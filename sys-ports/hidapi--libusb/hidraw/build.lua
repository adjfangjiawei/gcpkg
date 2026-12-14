-- sys-ports/hidapi--libusb/hidraw -- Atomic Linux hidraw backend (`linux/hid.c` -> `libhidapi-hidraw`).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local fs = ctx.fs
        local acq = ctx.use("plugins/acquire/source-acquire")
        local cc = ctx.use("plugins/systems/cc")
        local pc = ctx.has("plugins/toolchain/pkgconfig") and ctx.use("plugins/toolchain/pkgconfig") or nil
        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir,
            port_dir = ctx.port_dir,
            log = ctx.log,
        })

        local incDst = util.join(ctx.prefix, "include", "hidapi")
        local libDir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incDst)
        fs.mkdirs(libDir)
        fs.copy(util.join(srcDir, "hidapi", "hidapi.h"), util.join(incDst, "hidapi.h"))

        local isShared = (ctx.features and ctx.features.shared == true)
        local udevDep = ctx.dep("sys-ports/systemd")
        local depIncs = { util.join(srcDir, "hidapi") }
        local depLibdirs = {}
        if udevDep then
            for _, d in ipairs(udevDep.includes or {}) do depIncs[#depIncs + 1] = d end
            for _, d in ipairs(udevDep.libdirs or {}) do depLibdirs[#depLibdirs + 1] = d end
        end

        cc.build_library(ctx, {
            name = "hidapi-hidraw",
            sources = { util.join(srcDir, "linux", "hid.c") },
            includes = depIncs,
            libdirs = depLibdirs,
            libs = { "udev", "pthread" },
            defines = { "_GNU_SOURCE" },
            shared = isShared,
            output_dir = libDir,
            version = ctx.version,
        })

        if pc then
            pc.write_pc({
                prefix = ctx.prefix,
                name = "hidapi-hidraw",
                version = ctx.version,
                description = "C Library for USB/Bluetooth HID device access (Linux hidraw backend)",
                libs = { "hidapi-hidraw" },
                libs_private = { "-ludev", "-lpthread" },
                cflags = "-I${includedir}/hidapi",
            })
        end

        return {
            scope = "store",
            portable = true,
            linkage = isShared and "shared" or "static",
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { libDir },
            libs = { "hidapi-hidraw" },
            binaries = {},
        }
    end,
}
