-- meson-tool 1.7.0 -- self-contained Meson build system tool port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

local function build(ctx)
    local bindir = ctx.prefix .. "/bin"
    local site = ctx.prefix .. "/lib/python3/site-packages"
    fs.mkdirs(bindir)
    fs.mkdirs(site)
    ctx.exec({ "cp", "-a", ctx.src .. "/mesonbuild", site .. "/mesonbuild" }, { cwd = ctx.src, log = ctx.log })
    ctx.exec({ "cp", "-a", ctx.src .. "/meson.py", site .. "/meson.py" }, { cwd = ctx.src, log = ctx.log })
    local wrapper = bindir .. "/meson"
    fs.write(wrapper, "#!/bin/sh\nPYTHONPATH=\"" .. site .. "${PYTHONPATH:+:$PYTHONPATH}\" exec python3 \"" .. site .. "/meson.py\" \"$@\"\n")
    ctx.exec({ "chmod", "+x", wrapper }, { cwd = bindir, log = ctx.log })
    if ctx.features.enabled["sanity"] then
        ctx.exec({ wrapper, "--version" }, { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
    end
    return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir }, defines = {}, link_flags = {}, compdb_files = {} }
end

return recipe.define {
    name = "meson-tool",
    version = "1.7.0",
    license = "Apache-2.0",
    homepage = "https://mesonbuild.com",
    description = "Self-contained Meson build system tool port",
    source = {
        url = "https://github.com/mesonbuild/meson/releases/download/1.7.0/meson-1.7.0.tar.gz",
        strip = 1,
    },
    dependencies = {},
    build = build,
    exports = { binaries = { "@PREFIX@/bin" } },
}
