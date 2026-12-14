local util = require("gcpkg.util")
local common = load_local("../_common.lua")

local function copy_tree(fs, srcDir, dstDir)
    if not fs.isdir(srcDir) then return end
    fs.mkdirs(dstDir)
    for _, name in ipairs(fs.listdir(srcDir) or {}) do
        local sp = util.join(srcDir, name)
        local dp = util.join(dstDir, name)
        if fs.isdir(sp) then
            copy_tree(fs, sp, dp)
        elseif fs.isfile(sp) and (name:match("%.h$") or name:match("%.hpp$")) then
            fs.copy(sp, dp)
        end
    end
end

return {
    resolve_inputs = common.resolve_inputs,
    build = function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local src = recipe.acquire_source(ctx)
        local incUnicode = util.join(ctx.prefix, "include", "unicode")
        local incLayout = util.join(ctx.prefix, "include", "layout")
        copy_tree(ctx.fs, util.join(src, "common", "unicode"), incUnicode)
        copy_tree(ctx.fs, util.join(src, "i18n", "unicode"), incUnicode)
        copy_tree(ctx.fs, util.join(src, "io", "unicode"), incUnicode)
        copy_tree(ctx.fs, util.join(src, "layoutex", "layout"), incLayout)
        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = {},
            libs = {},
            linkage = "header-only",
        }
    end,
}
