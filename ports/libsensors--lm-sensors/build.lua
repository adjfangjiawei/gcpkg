-- libsensors 3.6.0 -- atomic lm-sensors hardware monitoring C library.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "libsensors--lm-sensors",
    version = "3.6.0",
    license = "LGPL-2.1",
    homepage = "https://hwmon.wiki.kernel.org/lm_sensors",
    description = "Hardware monitoring atomic C library (libsensors)",
    source = {
        url = "https://codeload.github.com/lm-sensors/lm-sensors/tar.gz/refs/tags/V3-6-0",
        sha256 = "0591f9fa0339f0d15e75326d0365871c2d4e2ed8aa1ff759b3a55d3734b7d197",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local j = tostring(ctx.jobs or 4)
        local link = ctx.linkage and ctx.linkage() or "static"
        local cmd = {
            "make", "-j" .. j,
            "CC=" .. ctx.env.CC,
            "BUILD_STATIC_LIB=" .. (link == "shared" and "0" or "1"),
            "BUILD_SHARED_LIB=" .. (link == "shared" and "1" or "0"),
            link == "shared" and "lib/libsensors.so.5.0.0" or "lib/libsensors.a",
        }
        ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
        local libdir = util.join(ctx.prefix, "lib")
        local incdir = util.join(ctx.prefix, "include", "sensors")
        fs.mkdirs(libdir)
        fs.mkdirs(incdir)
        ctx.exec({ "sh", "-c", "cp -af lib/libsensors.a lib/libsensors.so* '" .. libdir .. "/' 2>/dev/null || true" }, { cwd = ctx.src, log = ctx.log })
        for _, h in ipairs({ "sensors.h", "error.h" }) do
            fs.copy(util.join(ctx.src, "lib", h), util.join(incdir, h))
            fs.copy(util.join(ctx.src, "lib", h), util.join(ctx.prefix, "include", h))
        end
        local res = {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { libdir },
            libs = { "sensors", "m" },
            binaries = {},
        }
        if link == "shared" then
            res.link_flags = { "-Wl,-rpath," .. libdir }
        end
        return res
    end,
}
