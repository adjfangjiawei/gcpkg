local common = load_local("../_common.lua")
return {
    build = function(ctx)
        return common.build_cli(ctx, "bsdcpio", "cpio", "bsdcpio_SOURCES")
    end,
}
