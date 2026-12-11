-- deno 2.2.3 -- standalone tool port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

local function build(ctx)
    local bindir = ctx.prefix .. "/bin"
    fs.mkdirs(bindir)
    for _, b in ipairs({ "deno" }) do
        local srcBin = ctx.src .. "/" .. b
        if fs.isfile(srcBin) then
            ctx.exec({ "cp", "-a", srcBin, bindir .. "/" .. b }, { cwd = ctx.src, log = ctx.log })
            ctx.exec({ "chmod", "+x", bindir .. "/" .. b }, { cwd = bindir, log = ctx.log })
        end
    end
    assert(fs.isfile(bindir .. "/deno"), "gcpkg: deno: bin/deno not found")
    if ctx.features.enabled["sanity"] then
        ctx.exec({ bindir .. "/deno", "--version" }, { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
    end
    return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir }, defines = {}, link_flags = {}, compdb_files = {} }
end

return recipe.define {
    name = "deno--denoland",
    version = "2.2.3",
    license = "MIT",
    homepage = "https://deno.com",
    description = "Secure standalone JavaScript, TypeScript, and WebAssembly runtime",
    source = {
        url = "https://github.com/denoland/deno/releases/download/v2.2.3/deno-x86_64-unknown-linux-gnu.zip",
        strip = 0,
    },
    dependencies = {},
    build = build,
    exports = { binaries = { "@PREFIX@/bin" } },
}
