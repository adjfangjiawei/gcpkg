-- libpq 17.2 -- atomic PostgreSQL client C library ONLY (no server/contrib binaries).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "libpq--postgresql",
    version = "17.2",
    license = "PostgreSQL",
    homepage = "https://www.postgresql.org/",
    description = "PostgreSQL atomic client C library (libpq)",
    source = {
        url = "https://ftp.postgresql.org/pub/source/v17.2/postgresql-17.2.tar.bz2",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local triplet = require("gcpkg.triplet")
        local link = ctx.linkage and ctx.linkage() or "static"
        local cfgCmd = {
            "./configure",
            "--prefix=" .. ctx.prefix,
            "--without-readline",
            "--without-zlib",
            "--without-icu",
            "--without-openssl",
            "--without-ldap",
            "--without-gssapi",
            "--disable-rpath",
            "--disable-nls",
        }
        for _, a in ipairs(triplet.autotools_args({ cc = ctx.env.CC, cxx = ctx.env.CXX }) or {}) do
            cfgCmd[#cfgCmd + 1] = a
        end
        ctx.exec(cfgCmd, { cwd = ctx.src, env = ctx.env, log = ctx.log })
        local jobs = tostring(ctx.jobs or 4)
        for _, sub in ipairs({ "src/port", "src/common", "src/interfaces/libpq" }) do
            ctx.exec({ "make", "-C", sub, "-j" .. jobs }, { cwd = ctx.src, env = ctx.env, log = ctx.log })
        end
        ctx.exec({ "make", "-C", "src/interfaces/libpq", "install" }, { cwd = ctx.src, env = ctx.env, log = ctx.log })
        ctx.exec({ "make", "-C", "src/include", "install" }, { cwd = ctx.src, env = ctx.env, log = ctx.log })
        -- Also install libpgcommon.a and libpgport.a for static linking of libpq.a
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(libdir)
        for _, pair in ipairs({
            { "src/common/libpgcommon.a", "libpgcommon.a" },
            { "src/port/libpgport.a", "libpgport.a" },
        }) do
            local p = util.join(ctx.src, pair[1])
            if fs.isfile(p) then fs.copy(p, util.join(libdir, pair[2])) end
        end
        if link == "static" then
            for _, f in ipairs(fs.listdir(libdir) or {}) do
                if f:match("^libpq%.so") then fs.rm(util.join(libdir, f)) end
            end
        end
        local res = {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { libdir },
            libs = { "pq", "pgcommon", "pgport", "pthread", "m" },
            binaries = {},
        }
        if link == "shared" then
            res.link_flags = { "-Wl,-rpath," .. libdir }
        end
        return res
    end,
}
