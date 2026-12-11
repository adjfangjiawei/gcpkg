-- bun 1.2.4 -- standalone tool port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

local function build(ctx)
    local bindir = ctx.prefix .. "/bin"
    fs.mkdirs(bindir)
    for _, b in ipairs({ "bun" }) do
        local srcBin = ctx.src .. "/" .. b
        if fs.isfile(srcBin) then
            ctx.exec({ "cp", "-a", srcBin, bindir .. "/" .. b }, { cwd = ctx.src, log = ctx.log })
            ctx.exec({ "chmod", "+x", bindir .. "/" .. b }, { cwd = bindir, log = ctx.log })
        end
    end
    assert(fs.isfile(bindir .. "/bun"), "gcpkg: bun: bin/bun not found")
    if ctx.features.enabled["sanity"] then
        ctx.exec({ bindir .. "/bun", "--version" }, { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
    end
    return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir }, defines = {}, link_flags = {}, compdb_files = {} }
end

return recipe.define {
    name = "bun--oven-sh",
    version = "1.2.4",
    license = "MIT",
    homepage = "https://bun.sh",
    description = "Fast all-in-one JavaScript/TypeScript runtime, bundler, and package manager",
    source = {
        url = "https://github.com/oven-sh/bun/releases/download/bun-v1.2.4/bun-linux-x64.zip",
        strip = 1,
    },
    dependencies = {},
    build = build,
    exports = { binaries = { "@PREFIX@/bin" } },
}
