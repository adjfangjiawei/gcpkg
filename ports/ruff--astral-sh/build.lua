-- ruff 0.9.9 -- standalone tool port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

local function build(ctx)
    local bindir = ctx.prefix .. "/bin"
    fs.mkdirs(bindir)
    for _, b in ipairs({ "ruff" }) do
        local srcBin = ctx.src .. "/" .. b
        if fs.isfile(srcBin) then
            ctx.exec({ "cp", "-a", srcBin, bindir .. "/" .. b }, { cwd = ctx.src, log = ctx.log })
            ctx.exec({ "chmod", "+x", bindir .. "/" .. b }, { cwd = bindir, log = ctx.log })
        end
    end
    assert(fs.isfile(bindir .. "/ruff"), "gcpkg: ruff: bin/ruff not found")
    if ctx.features.enabled["sanity"] then
        ctx.exec({ bindir .. "/ruff", "--version" }, { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
    end
    return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir }, defines = {}, link_flags = {}, compdb_files = {} }
end

return recipe.define {
    name = "ruff--astral-sh",
    version = "0.9.9",
    license = "MIT",
    homepage = "https://docs.astral.sh/ruff/",
    description = "Extremely fast standalone Python linter and formatter",
    source = {
        url = "https://github.com/astral-sh/ruff/releases/download/0.9.9/ruff-x86_64-unknown-linux-gnu.tar.gz",
        strip = 1,
    },
    dependencies = {},
    build = build,
    exports = { binaries = { "@PREFIX@/bin" } },
}
