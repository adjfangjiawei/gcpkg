-- Pure OS Package Manager Auto-Dispatcher (Boundary #2, #79).
-- NEVER exports bare `/usr/include` or `/usr/lib`! Delegates strictly to the active
-- `@os-pkg-mgr` plugin resolved in this port's declared dependency scope.
return {
    init = function(scope, _)
        local mgr = scope:use("@os-pkg-mgr")
        local function resolve_pkg_name(pkgMap)
            local pkg = pkgMap
            if type(pkgMap) == "table" then
                pkg = pkgMap[mgr.name] or pkgMap.package or pkgMap.default
            end
            if type(pkg) ~= "string" or pkg == "" then
                error("channels/system: no package mapping provided for active OS package manager '" .. tostring(mgr.name) .. "'")
            end
            return pkg
        end
        local function install_pkg(ctx, pkgMap, opts)
            return mgr.install(ctx, resolve_pkg_name(pkgMap), opts)
        end
        local function probe_binding(ctx, pkgMap)
            if type(mgr.probe_binding) == "function" then
                return mgr.probe_binding(ctx, resolve_pkg_name(pkgMap))
            end
            if type(mgr.query) == "function" then
                local pkg = resolve_pkg_name(pkgMap)
                local ok, ver = mgr.query(pkg)
                if not ok then return { installed = false } end
                return { installed = true, actual_version = ver, origin = tostring(mgr.name) .. ":" .. pkg .. "=" .. tostring(ver or "") }
            end
            return { installed = false }
        end
        local function uninstall_host_pkgs(ctx, pkgNames, opts)
            if type(mgr.uninstall_host_pkgs) ~= "function" then
                error("channels/system: active OS package manager '" .. tostring(mgr.name) .. "' does not implement uninstall_host_pkgs()")
            end
            return mgr.uninstall_host_pkgs(ctx, pkgNames, opts)
        end
        local api = {
            name = "system",
            delegate = mgr.name,
            install = install_pkg,
            query = mgr.query,
            probe_binding = probe_binding,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            services = { channel = { system = { name = "system", impl = api, priority = 5 } } },
        }
    end,
}
