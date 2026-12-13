-- Nix Store Channel Plugin (Boundaries #41-#45).
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/nix-cli")

        local function nix_bin()
            if cli and type(cli.bin_map) == "table" and cli.bin_map.nix then return cli.bin_map.nix end
            if cli and cli.prefix then
                local cand = util.join(cli.prefix, "bin", "nix")
                if fs.isfile(cand) then return cand end
            end
            error("E_HOST_TOOL_FORBIDDEN: nix missing from installed sys-ports/nix-cli")
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local ref = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.nix) or tostring(pkgSpec or "")
            if ref == "" then error("channels/nix: empty flake/attr ref") end
            local out, code, err = scope:capture({ nix_bin(), "build", "--no-link", "--print-out-paths", ref }, { clean_env = true })
            if code ~= 0 or not out then
                error("channels/nix: nix build failed for '" .. ref .. "': " .. tostring(err or ""))
            end
            local owned = {}
            for _, pfx in ipairs(util.lines(out)) do
                pfx = util.trim(pfx)
                if pfx ~= "" and fs.isdir(pfx) then
                    for _, rel in ipairs(fs.walk_files(pfx) or {}) do owned[#owned + 1] = util.join(pfx, rel) end
                end
            end
            local projected = ext.project_package_files(ctx, owned, opts)
            projected.channel = { provider = "plugins/channels/nix", package = ref }
            projected.system_effects = { "nix:" .. ref }
            return projected
        end

        local api = { name = "nix", install = install_pkg }
        return {
            api = api,
            services = { channel = { nix = { name = "nix", impl = api, priority = 50 } } },
        }
    end,
}
