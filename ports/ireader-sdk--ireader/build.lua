-- ireader-sdk master -- atomic C/C++ utility headers & core library for ireader/media-server.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "ireader-sdk--ireader",
    version = "master",
    license = "MIT",
    homepage = "https://github.com/ireader/sdk",
    description = "ireader cross-platform C/C++ SDK headers and digest/base64 utilities",
    source = {
        url = "https://codeload.github.com/ireader/sdk/tar.gz/refs/heads/master",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir)
        fs.mkdirs(libdir)
        ctx.exec({ "cp", "-af", util.join(ctx.src, "include") .. "/.", incdir .. "/" }, { log = ctx.log })
        if fs.isdir(util.join(ctx.src, "libhttp", "include")) then
            ctx.exec({ "cp", "-af", util.join(ctx.src, "libhttp", "include") .. "/.", incdir .. "/" }, { log = ctx.log })
        end
        local cc = ctx.env.CC or "cc"
        local ar = ctx.env.AR or "ar"
        local objs = {}
        local srcs = {
            util.join(ctx.src, "source", "base64.c"),
            util.join(ctx.src, "source", "digest", "md5.c"),
            util.join(ctx.src, "source", "digest", "sha.c"),
            util.join(ctx.src, "source", "uri-parse.c"),
        }
        for i, s in ipairs(srcs) do
            if fs.isfile(s) then
                local o = util.join(ctx.src, "_sdk_" .. tostring(i) .. ".o")
                ctx.exec({ cc, "-O2", "-fPIC", "-DOS_LINUX", "-I" .. incdir, "-c", s, "-o", o }, { cwd = ctx.src, log = ctx.log })
                objs[#objs + 1] = o
            end
        end
        if #objs > 0 then
            local cmd = { ar, "rcs", util.join(libdir, "libireadersdk.a") }
            for _, o in ipairs(objs) do cmd[#cmd + 1] = o end
            ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
        end
        return {
            includes = { incdir },
            libdirs = { libdir },
            libs = { "ireadersdk" },
            binaries = {},
        }
    end,
}
