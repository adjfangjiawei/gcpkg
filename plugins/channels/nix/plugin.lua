-- Nix Store Channel Plugin (Boundaries #41-#45, #79).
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

        local function extract_ref(pkgSpec)
            local ref = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.nix) or tostring(pkgSpec or "")
            return util.trim(ref)
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local ref = extract_ref(pkgSpec)
            if ref == "" or ref:sub(1, 1) == "-" then error("channels/nix: invalid flake/attr ref: " .. tostring(ref)) end
            local out, code, err = scope:capture({ nix_bin(), "build", "--no-link", "--print-out-paths", "--", ref }, { clean_env = true })
            if code ~= 0 or not out then
                error("channels/nix: nix build failed for '" .. ref .. "': " .. tostring(err or ""))
            end
            local owned = {}
            local storePaths = {}
            for _, pfx in ipairs(util.lines(out)) do
                pfx = util.trim(pfx)
                if pfx ~= "" and fs.isdir(pfx) then
                    storePaths[#storePaths + 1] = pfx
                    for _, rel in ipairs(fs.walk_files(pfx) or {}) do owned[#owned + 1] = util.join(pfx, rel) end
                end
            end
            local firstPath = storePaths[1] or ref
            local parsedVer = util.basename(firstPath):match("%-([%d][%d%.%w%-]*)$") or "nix"
            local projected = ext.project_package_files(ctx, owned, opts)
            projected.actual_version = parsedVer
            projected.external_origin = firstPath
            projected.channel = { provider = "plugins/channels/nix", package = ref, store_paths = storePaths }
            projected.system_effects = { "nix:" .. ref }
            projected.host_provenance = {
                channel = "plugins/channels/nix",
                ownership = "referenced",
                requested_packages = { ref },
                referenced_packages = { ref },
                installed_packages = {},
                transitive_installed = {},
                host_paths_never_delete = true,
            }
            return projected
        end

        local function probe_binding(_, pkgSpec)
            local ref = extract_ref(pkgSpec)
            if ref == "" or ref:sub(1, 1) == "-" then return { installed = false } end
            local out, code = scope:capture({ nix_bin(), "path-info", "--", ref }, { clean_env = true })
            if code ~= 0 or not out then return { installed = false } end
            local pfx = util.trim(util.lines(out)[1] or "")
            if pfx == "" or not fs.isdir(pfx) then return { installed = false } end
            return {
                installed = true,
                actual_version = util.basename(pfx):match("%-([%d][%d%.%w%-]*)$") or "nix",
                origin = pfx,
            }
        end

        local function liveness_check(m)
            if not (m and type(m.channel) == "table" and m.channel.provider == "plugins/channels/nix") then return nil end
            for _, p in ipairs(m.channel.store_paths or {}) do
                if not fs.isdir(p) then
                    return { ok = false, reason = "nix store path vanished: " .. tostring(p) }
                end
            end
            return { ok = true }
        end

        local api = { name = "nix", install = install_pkg, probe_binding = probe_binding }
        return {
            api = api,
            hooks = { liveness_check = { fn = liveness_check, priority = 10 } },
            services = { channel = { nix = { name = "nix", impl = api, priority = 50 } } },
        }
    end,
}
