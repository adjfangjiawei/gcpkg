-- draco-tools 1.5.7 -- atomic Draco CLI utilities (draco_encoder, draco_decoder) linking libdraco.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "draco--google/tools",
    version = "1.5.7",
    license = "Apache-2.0",
    homepage = "https://google.github.io/draco/",
    description = "Atomic Draco CLI utilities (draco_encoder, draco_decoder) linked against libdraco",
    source = {
        url = "https://codeload.github.com/google/draco/tar.gz/refs/tags/1.5.7",
        strip = 1,
    },
    dependencies = { "draco--google/lib" },
    build = function(ctx)
        local libdraco = assert(ctx.dep("draco--google/lib"), "gcpkg: draco-tools requires libdraco")
        local inc = util.join(libdraco.prefix, "include")
        local libdir = util.join(libdraco.prefix, "lib")
        local cxx = ctx.env.CXX or "c++"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        local tools = {
            { name = "draco_encoder", src = util.join(ctx.src, "src", "draco", "tools", "draco_encoder.cc") },
            { name = "draco_decoder", src = util.join(ctx.src, "src", "draco", "tools", "draco_decoder.cc") },
        }
        for _, t in ipairs(tools) do
            local out = util.join(bindir, t.name)
            ctx.exec({
                cxx, "-std=c++17", "-O2",
                "-I" .. inc,
                "-I" .. util.join(ctx.src, "src"),
                t.src,
                "-L" .. libdir,
                "-Wl,-rpath," .. libdir,
                "-ldraco",
                "-o", out,
            }, { cwd = ctx.src, log = ctx.log })
        end
        return {
            includes = {},
            libdirs = {},
            libs = {},
            binaries = { bindir },
        }
    end,
}
