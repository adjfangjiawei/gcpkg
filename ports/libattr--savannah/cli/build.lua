-- attr-cli 2.5.2 -- atomic extended attribute CLI tools (attr, getfattr, setfattr).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "libattr--savannah/cli",
    version = "2.5.2",
    license = "GPL-2.0",
    homepage = "https://savannah.nongnu.org/projects/attr",
    description = "Extended attribute CLI tools (attr, getfattr, setfattr) linking libattr",
    source = {
        url = "https://download.savannah.nongnu.org/releases/attr/attr-2.5.2.tar.gz",
        sha256 = "39bf67452fa41d0948c2197601053f48b3d78a029389734332a6309a680c6c87",
        strip = 1,
    },
    dependencies = { "libattr--savannah" },
    build = function(ctx)
        local dep = assert(ctx.dep("libattr"), "gcpkg: attr-cli requires libattr")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        local cfgdir = util.join(ctx.src, "_gcpkg_cfg")
        fs.mkdirs(bindir)
        fs.mkdirs(cfgdir)
        fs.write(util.join(cfgdir, "config.h"), [[
#define VERSION "2.5.2"
#define PACKAGE "attr"
#define LOCALEDIR "/usr/share/locale"
#define HAVE_ALLOCA_H 1
#define HAVE_ATTR_ATTRIBUTES_H 1
#define HAVE_SYS_XATTR_H 1
]])
        local libdir = util.join(dep.prefix, "lib")
        local misc = {
            util.join(ctx.src, "libmisc", "high_water_alloc.c"),
            util.join(ctx.src, "libmisc", "next_line.c"),
            util.join(ctx.src, "libmisc", "quote.c"),
            util.join(ctx.src, "libmisc", "unquote.c"),
            util.join(ctx.src, "libmisc", "walk_tree.c"),
        }
        for _, tool in ipairs({ "attr", "getfattr", "setfattr" }) do
            local cmd = {
                cc, "-O2", "-DHAVE_CONFIG_H", "-D_GNU_SOURCE",
                "-I" .. cfgdir,
                "-I" .. util.join(ctx.src, "include"),
                "-I" .. util.join(dep.prefix, "include"),
                util.join(ctx.src, "tools", tool .. ".c"),
            }
            for _, m in ipairs(misc) do cmd[#cmd + 1] = m end
            cmd[#cmd + 1] = "-L" .. libdir
            cmd[#cmd + 1] = "-Wl,-rpath," .. libdir
            cmd[#cmd + 1] = "-lattr"
            cmd[#cmd + 1] = "-o"
            cmd[#cmd + 1] = util.join(bindir, tool)
            ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
        end
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
