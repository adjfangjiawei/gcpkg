-- Native `gcpkg-intercept` binary locator plugin (`plugins/toolchain/intercept`).
local util = require("gcpkg.util")

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local isWin = (util.path_sep() == ";")
        local function binary_path()
            local cand = util.join(manifest.prefix, "bin", isWin and "gcpkg-intercept.exe" or "gcpkg-intercept")
            if fs.isfile(cand) then return cand end
            return nil
        end
        local api = { binary_path = binary_path }
        return {
            api = api,
            services = { compdb_intercept = { native = { name = "native", impl = api, priority = 20 } } },
        }
    end,
}
