-- sys-ports/hidapi--libusb -- Atomic direct-C build (ZERO CMake, ZERO `/usr/include` leak!).
-- Builds `libhidapi-libusb` (and `libhidapi-hidraw` on Linux when enabled) directly via `plugins/systems/cc`.
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local fs = ctx.fs
        if ctx.mode == "apt" or ctx.mode == "dnf" then
            local ch = ctx.use("plugins/channels/" .. ctx.mode)
            return ch.install(ctx, ctx.mode_def.channel)
        end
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
        local libusbHdr = util.join(srcDir, "libusb", "hidapi_libusb.h")
        if fs.isfile(libusbHdr) then
            fs.copy(libusbHdr, util.join(incDst, "hidapi_libusb.h"))
        end

        local isShared = (ctx.features and ctx.features.shared == true)
        local libusbDep = ctx.dep("sys-ports/libusb")
        local depIncs = { util.join(srcDir, "hidapi") }
        local depLibdirs = {}
        if libusbDep then
            for _, d in ipairs(libusbDep.includes or {}) do depIncs[#depIncs + 1] = d end
            for _, d in ipairs(libusbDep.libdirs or {}) do depLibdirs[#depLibdirs + 1] = d end
        end

        local libs = {}
        local libusbSrc = util.join(srcDir, "libusb", "hid.c")
        if fs.isfile(libusbSrc) then
            cc.build_library(ctx, {
                name = "hidapi-libusb",
                sources = { libusbSrc },
                includes = depIncs,
                libdirs = depLibdirs,
                libs = { "usb-1.0", "pthread" },
                defines = { "_GNU_SOURCE" },
                shared = isShared,
                output_dir = libDir,
                version = ctx.version,
            })
            libs[#libs + 1] = "hidapi-libusb"
            if pc then
                pc.write_pc({
                    prefix = ctx.prefix,
                    name = "hidapi-libusb",
                    version = ctx.version,
                    description = "C Library for USB/Bluetooth HID device access (libusb backend)",
                    libs = { "hidapi-libusb" },
                    libs_private = { "-lusb-1.0", "-lpthread" },
                    cflags = "-I${includedir}/hidapi",
                })
            end
        end

        return {
            scope = "store",
            portable = true,
            linkage = isShared and "shared" or "static",
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { libDir },
            libs = libs,
            binaries = {},
        }
    end,
}
