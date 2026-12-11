-- biome 1.9.4 -- standalone JS/TS/JSON/CSS formatter and linter.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

local function build(ctx)
    local bindir = ctx.prefix .. "/bin"
    fs.mkdirs(bindir)
    for _, f in ipairs(fs.listdir(ctx.src) or {}) do
        local p = ctx.src .. "/" .. f
        if not f:match("^%.") and fs.isfile(p) then
            ctx.exec({ "cp", "-a", p, bindir .. "/biome" }, { cwd = ctx.src, log = ctx.log })
            ctx.exec({ "chmod", "+x", bindir .. "/biome" }, { cwd = bindir, log = ctx.log })
            break
        end
    end
    if ctx.features.enabled["sanity"] then
        ctx.exec({ bindir .. "/biome", "--version" }, { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
    end
    return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir }, defines = {}, link_flags = {}, compdb_files = {} }
end

return recipe.define {
    name = "biome--biomejs",
    version = "1.9.4",
    license = "MIT OR Apache-2.0",
    homepage = "https://biomejs.dev",
    description = "Fast standalone formatter and linter for JavaScript, TypeScript, JSON, and CSS",
    source = {
        url = "https://github.com/biomejs/biome/releases/download/cli%2Fv1.9.4/biome-linux-x64",
        strip = 0,
    },
    dependencies = {},
    build = build,
    exports = { binaries = { "@PREFIX@/bin" } },
}
