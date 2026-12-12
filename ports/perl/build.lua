-- perl 5.40.1 -- Perl 5 interpreter built from source as a tool port.
local recipe = require("gcpkg.recipe")

local function build(ctx)
    local cmd = {
        "sh", "Configure", "-des",
        "-Dprefix=" .. ctx.prefix,
        "-Dcc=" .. ctx.compiler.wrapper_cc,
        "-Dfirstmakefile=GNUmakefile",
    }
    for _, a in ipairs(ctx.all_args()) do
        cmd[#cmd + 1] = tostring(a)
    end
    ctx.exec(cmd, { cwd = ctx.src, log = ctx.log, env = ctx.env })
    ctx.exec({ "make", "-f", "GNUmakefile", "-j" .. tostring(ctx.jobs) }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
    ctx.exec({ "make", "-f", "GNUmakefile", "install" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
    return {
        includes = {}, libdirs = { ctx.prefix .. "/lib" }, libs = {},
        binaries = { ctx.prefix .. "/bin" }, defines = {}, link_flags = {}, compdb_files = {},
    }
end

return recipe.define {
    build = build,
    exports = { libdirs = { "@LIBDIR@" }, binaries = { "@PREFIX@/bin" } },
}
