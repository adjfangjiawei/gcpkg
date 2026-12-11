-- lmdb-tools 0.9.31 -- atomic LMDB CLI utilities (mdb_copy, mdb_dump, mdb_load, mdb_stat) linking liblmdb.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "lmdb-tools--lmdb",
    version = "0.9.31",
    license = "OLDAP-2.8",
    homepage = "https://github.com/LMDB/lmdb",
    description = "Atomic LMDB CLI tools (mdb_copy, mdb_dump, mdb_load, mdb_stat) linking liblmdb",
    source = {
        url = "https://codeload.github.com/LMDB/lmdb/tar.gz/refs/tags/LMDB_0.9.31",
        sha256 = "dd70a8c67807b3b8532b3e987b0a4e998962ecc28643e1af5ec77696b081c9b0",
        strip = 1,
    },
    dependencies = { "liblmdb--lmdb" },
    build = function(ctx)
        local dep = assert(ctx.dep("liblmdb"), "gcpkg: lmdb-tools requires liblmdb")
        local d = util.join(ctx.src, "libraries", "liblmdb")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        local inc = util.join(dep.prefix, "include")
        local libdir = util.join(dep.prefix, "lib")
        for _, tool in ipairs({ "mdb_copy", "mdb_dump", "mdb_load", "mdb_stat" }) do
            ctx.exec({
                cc, "-O2", "-pthread",
                "-I" .. inc,
                util.join(d, tool .. ".c"),
                "-L" .. libdir,
                "-Wl,-rpath," .. libdir,
                "-llmdb", "-lpthread",
                "-o", util.join(bindir, tool),
            }, { cwd = d, log = ctx.log })
        end
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
