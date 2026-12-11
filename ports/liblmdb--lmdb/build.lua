-- liblmdb 0.9.31 -- atomic LMDB transactional key/value C library ONLY.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "liblmdb--lmdb",
    version = "0.9.31",
    license = "OLDAP-2.8",
    homepage = "https://github.com/LMDB/lmdb",
    description = "Memory-mapped transactional key/value store (atomic C library)",
    source = {
        url = "https://codeload.github.com/LMDB/lmdb/tar.gz/refs/tags/LMDB_0.9.31",
        sha256 = "dd70a8c67807b3b8532b3e987b0a4e998962ecc28643e1af5ec77696b081c9b0",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local d = util.join(ctx.src, "libraries", "liblmdb")
        local cc = ctx.env.CC or "cc"
        local ar = ctx.env.AR or "ar"
        local link = ctx.linkage and ctx.linkage() or "static"
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir)
        fs.mkdirs(libdir)
        fs.copy(util.join(d, "lmdb.h"), util.join(incdir, "lmdb.h"))
        local objs = {}
        for _, f in ipairs({ "mdb.c", "midl.c" }) do
            local o = util.join(d, "_" .. f .. ".o")
            ctx.exec({ cc, "-O2", "-fPIC", "-pthread", "-W", "-Wall", "-Wno-unused-parameter", "-c", util.join(d, f), "-o", o }, { cwd = d, log = ctx.log })
            objs[#objs + 1] = o
        end
        if link == "shared" then
            ctx.exec({ cc, "-shared", "-Wl,-soname,liblmdb.so", objs[1], objs[2], "-pthread", "-o", util.join(libdir, "liblmdb.so") }, { cwd = d, log = ctx.log })
        else
            ctx.exec({ ar, "rcs", util.join(libdir, "liblmdb.a"), objs[1], objs[2] }, { cwd = d, log = ctx.log })
        end
        local res = {
            includes = { incdir },
            libdirs = { libdir },
            libs = { "lmdb", "pthread" },
            binaries = {},
        }
        if link == "shared" then
            res.link_flags = { "-Wl,-rpath," .. libdir }
        end
        return res
    end,
}
