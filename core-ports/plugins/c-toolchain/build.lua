-- Core C/C++ toolchain plugin port (`core-ports/plugins/c-toolchain/build.lua`).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "plugins/c-toolchain",
    version = "1.0.0",
    build = function(ctx)
        local dst = util.join(ctx.prefix, "share", "gcpkg-plugins", "c-toolchain")
        fs.mkdirs(dst)
        for _, f in ipairs({
            "plugin.lua", "features.yaml", "rules.yaml", "tools.yaml",
            "cxx_abi_rules.lua", "platform.lua", "elf.lua", "host_facts.lua",
            "tools.lua", "toolchain.lua", "triplet.lua", "compat.lua", "compdb.lua", "inject.lua",
        }) do
            local src = util.join(ctx.port_dir, f)
            if fs.isfile(src) then fs.copy(src, util.join(dst, f)) end
        end
        return {}
    end,
}
