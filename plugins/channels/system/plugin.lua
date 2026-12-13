-- Pure OS Package Manager Auto-Dispatcher (Boundary #2).
-- NEVER exports bare `/usr/include` or `/usr/lib`! Delegates strictly to the active
-- `@os-pkg-mgr` plugin resolved in this port's declared dependency scope.
return {
    init = function(scope, _)
        local mgr = scope:use("@os-pkg-mgr")
        local function install_pkg(ctx, pkgMap, opts)
            local pkg = pkgMap
            if type(pkgMap) == "table" then
                pkg = pkgMap[mgr.name] or pkgMap.default
            end
            if not pkg or pkg == "" then
                error("channels/system: no package mapping provided for active OS package manager '" .. tostring(mgr.name) .. "'")
            end
            return mgr.install(ctx, pkg, opts)
        end
        local api = { name = "system", delegate = mgr.name, install = install_pkg, query = mgr.query }
        return {
            api = api,
            services = { channel = { system = { name = "system", impl = api, priority = 5 } } },
        }
    end,
}
