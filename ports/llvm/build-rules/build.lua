-- llvm-build-rules 1.0.0 -- build-helper port providing atomic LLVM component CMake rules.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "llvm/build-rules",
    version = "1.0.0",
    license = "0BSD",
    homepage = "https://llvm.org",
    description = "Reusable gcpkg Lua build rules for atomic LLVM CMake component ports",
    dependencies = {},
    build = function(ctx)
        local dstDir = util.join(ctx.prefix, "share", "gcpkg-rules")
        fs.mkdirs(dstDir)
        local srcRule = util.join(ctx.port_dir, "rules.lua")
        local data = assert(fs.read(srcRule), "llvm-build-rules: rules.lua missing")
        fs.write(util.join(dstDir, "llvm.lua"), data)
        return {
            scope = "store",
            includes = {},
            libdirs = {},
            libs = {},
            binaries = {},
        }
    end,
}
