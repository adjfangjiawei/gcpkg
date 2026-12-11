-- uv 0.6.5 -- standalone tool port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

local function build(ctx)
    local bindir = ctx.prefix .. "/bin"
    fs.mkdirs(bindir)
    for _, b in ipairs({ "uv", "uvx" }) do
        local srcBin = ctx.src .. "/" .. b
        if fs.isfile(srcBin) then
            ctx.exec({ "cp", "-a", srcBin, bindir .. "/" .. b }, { cwd = ctx.src, log = ctx.log })
            ctx.exec({ "chmod", "+x", bindir .. "/" .. b }, { cwd = bindir, log = ctx.log })
        end
    end
    assert(fs.isfile(bindir .. "/uv"), "gcpkg: uv: bin/uv not found")
    if ctx.features.enabled["sanity"] then
        ctx.exec({ bindir .. "/uv", "--version" }, { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
    end
    return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir }, defines = {}, link_flags = {}, compdb_files = {} }
end

return recipe.define {
    name = "uv--astral-sh",
    version = "0.6.5",
    license = "Apache-2.0 OR MIT",
    homepage = "https://docs.astral.sh/uv/",
    description = "Extremely fast standalone Python package and project manager",
    source = {
        url = "https://github.com/astral-sh/uv/releases/download/0.6.5/uv-x86_64-unknown-linux-gnu.tar.gz",
        strip = 1,
    },
    dependencies = {},
    build = build,
    exports = { binaries = { "@PREFIX@/bin" } },
}
