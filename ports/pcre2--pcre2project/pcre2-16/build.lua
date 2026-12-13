local common = load_local("../_common.lua")
return {
    build = function(ctx) return common.build_width(ctx, 16) end,
}
