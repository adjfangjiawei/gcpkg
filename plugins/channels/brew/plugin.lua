-- Homebrew Channel Plugin (Boundaries #41-#45).
-- Homebrew installs every formula into its own isolated Cellar prefix (`brew --prefix <pkg>`),
-- which we project cleanly into `<ctx.prefix>` without ever leaking `/opt/homebrew/include`!
local util = require("gcpkg.util")
local version = require("gcpkg.version")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/brew-cli")

        local function brew_bin()
            if cli and type(cli.bin_map) == "table" and cli.bin_map.brew then return cli.bin_map.brew end
            if cli and cli.prefix then
                local cand = util.join(cli.prefix, "bin", "brew")
                if fs.isfile(cand) then return cand end
            end
            error("E_HOST_TOOL_FORBIDDEN: brew missing from installed sys-ports/brew-cli")
        end

        local function query_installed(pkg)
            local out, code = scope:capture({ brew_bin(), "list", "--versions", "--", pkg }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            local ver = util.trim(out):match("^%S+%s+(%S+)")
            return ver ~= nil, ver
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.brew) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then error("channels/brew: invalid formula: " .. tostring(pkg)) end

            local installed, rawVer = query_installed(pkg)
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: Homebrew formula '" .. pkg .. "' not installed; pass --allow-host-install or run: brew install " .. pkg)
                end
                scope:exec({ brew_bin(), "install", "--", pkg }, { log = ctx and ctx.log, clean_env = true })
                installed, rawVer = query_installed(pkg)
                if not installed then error("channels/brew: formula '" .. pkg .. "' missing after brew install") end
            end

            local normVer = tostring(rawVer or ""):gsub("_%d+$", "")
            local verRange = opts.version_range or (ctx and ctx.doc and ctx.doc.version_range)
            if verRange and normVer ~= "" and not version.satisfies(normVer, verRange) then
                error("E_CHANNEL_VERSION_MISMATCH: brew formula '" .. pkg .. "' version " .. normVer .. " violates " .. tostring(verRange))
            end

            local pfxOut, pCode = scope:capture({ brew_bin(), "--prefix", "--", pkg }, { clean_env = true })
            local cellar = (pCode == 0 and pfxOut) and util.trim(pfxOut) or nil
            if not cellar or not fs.isdir(cellar) then
                error("channels/brew: cannot locate Cellar prefix for '" .. pkg .. "'")
            end
            local owned = {}
            for _, rel in ipairs(fs.walk_files(cellar) or {}) do
                owned[#owned + 1] = util.join(cellar, rel)
            end
            local projected = ext.project_package_files(ctx, owned, opts)
            projected.actual_version = normVer ~= "" and normVer or rawVer
            projected.channel = { provider = "plugins/channels/brew", package = pkg, raw_version = rawVer }
            projected.system_effects = { "brew:" .. pkg }
            return projected
        end

        local api = { name = "brew", query = query_installed, install = install_pkg }
        return {
            api = api,
            services = {
                os_pkg_mgr = { brew = { name = "brew", impl = api, priority = 10 } },
                channel = { brew = { name = "brew", impl = api, priority = 10 } },
            },
        }
    end,
}
