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
    build = build,
    exports = { binaries = { "@PREFIX@/bin" } },
}
