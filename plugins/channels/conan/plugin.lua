-- Conan Channel & Inner-Package-Manager Injection Plugin (Boundaries #47, #78, #79).
-- Uses strictly declared `sys-ports/conan-cli` (ZERO bare `conan` on host PATH!) and
-- emits clean `CONAN_*` variables ONLY (obsolete `CANON_*` typo aliases completely removed!).
local util = require("gcpkg.util")
local json = require("gcpkg.json")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        local cli = scope:dep("sys-ports/conan-cli")

        local function conan_bin()
            if cli and type(cli.bin_map) == "table" and cli.bin_map.conan then return cli.bin_map.conan end
            if cli and cli.prefix then
                for _, n in ipairs({ "conan", "conan.exe", "conan.cmd" }) do
                    local cand = util.join(cli.prefix, "bin", n)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: conan missing from installed sys-ports/conan-cli")
        end

        local function extract_ref(spec)
            local raw = type(spec) == "table" and (spec.package or spec.conan or spec.ref) or spec
            if type(raw) ~= "string" then return "" end
            return util.trim(raw)
        end

        local function resolve(ctx, spec, opts)
            opts = opts or {}
            local ref = extract_ref(spec)
            if ref == "" or ref:match("^%-") then
                error("channels/conan: invalid package reference: " .. tostring(ref))
            end
            local out, code = scope:capture({ conan_bin(), "cache", "path", ref }, { clean_env = true })
            if code ~= 0 or not out then
                error("channels/conan: cannot locate cached package '" .. ref .. "'")
            end
            local pfx = util.trim(util.lines(out)[1] or "")
            if pfx == "" or not fs.isdir(pfx) then
                error("channels/conan: non-existent cache directory for '" .. ref .. "': " .. pfx)
            end
            local owned = {}
            for _, rel in ipairs(fs.walk_files(pfx) or {}) do owned[#owned + 1] = util.join(pfx, rel) end
            local projected = ext.project_package_files(ctx, owned, opts)
            projected.actual_version = ref:match("/([^@#:%s]+)") or "conan"
            projected.external_origin = pfx
            projected.channel = { provider = "plugins/channels/conan", package = ref, prefix = pfx }
            projected.system_effects = { "conan:" .. ref }
            projected.host_provenance = {
                channel = "plugins/channels/conan",
                ownership = "referenced",
                requested_packages = { ref },
                referenced_packages = { ref },
                installed_packages = {},
                transitive_installed = {},
                host_paths_never_delete = true,
            }
            return projected
        end

        local function probe_binding(_, spec)
            local ref = extract_ref(spec)
            if ref == "" or ref:match("^%-") then return { installed = false } end
            local out, code = scope:capture({ conan_bin(), "cache", "path", ref }, { clean_env = true })
            if code ~= 0 or not out then return { installed = false } end
            local pfx = util.trim(util.lines(out)[1] or "")
            if pfx == "" or not fs.isdir(pfx) then return { installed = false } end
            return {
                installed = true,
                actual_version = ref:match("/([^@#:%s]+)") or "conan",
                origin = pfx,
            }
        end

        local function liveness_check(m)
            if not (m and type(m.channel) == "table" and m.channel.provider == "plugins/channels/conan") then return nil end
            if m.channel.prefix and not fs.isdir(m.channel.prefix) then
                return { ok = false, reason = "conan cache directory vanished: " .. tostring(m.channel.prefix) }
            end
            return { ok = true }
        end

        -- Clean `CONAN_*` injection hook for chained `systems: [conan, cmake]` (Boundary #78).
        local function inject_write(ictx)
            local dir = ictx.dir
            local sep = util.path_sep()
            local conanJson = util.join(dir, "gcpkg-conan.json")
            local conanEnv = util.join(dir, "gcpkg-conan-env.sh")
            local envMap = {
                CONAN_DEPS_JSON = conanJson,
                CONAN_ENV_FILE = conanEnv,
                CONAN_INJECT_DIR = dir,
                CONAN_PREFIX_PATH = table.concat(ictx.prefixes or {}, sep),
                CONAN_INCLUDE_PATH = table.concat(ictx.includes or {}, sep),
                CONAN_LIBRARY_PATH = table.concat(ictx.libdirs or {}, sep),
                CONAN_PKG_CONFIG_PATH = table.concat(ictx.pkgconfig_dirs or {}, sep),
            }
            fs.mkdirs(dir)
            fs.write(conanJson, json.encode({ inner_package_manager = "conan", environment = envMap, deps = ictx.deps or {} }) .. "\n")
            local lines = { "# Generated by gcpkg plugins/channels/conan" }
            for _, k in ipairs(util.keys(envMap)) do
                lines[#lines + 1] = "export " .. k .. "='" .. tostring(envMap[k]):gsub("'", "'\\''") .. "'"
            end
            fs.write(conanEnv, table.concat(lines, "\n") .. "\n")
            return { files = { conan = conanJson, conan_env = conanEnv }, env = envMap }
        end

        local api = {
            name = "conan",
            resolve = resolve,
            install = resolve,
            probe_binding = probe_binding,
            inject_write = inject_write,
        }
        return {
            api = api,
            hooks = {
                inject_write = { fn = inject_write, priority = 20 },
                liveness_check = { fn = liveness_check, priority = 10 },
            },
            services = { channel = { conan = { name = "conan", impl = api, priority = 50 } } },
        }
    end,
}
