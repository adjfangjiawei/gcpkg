-- absl-synchronization 20240722.0 -- atomic Abseil synchronization component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local triplet = require("gcpkg.triplet")

local function flag(v)
    local s = triplet.scalar(v)
    return (s ~= "" and s ~= "0") and "TRUE" or "FALSE"
end

return recipe.cmake {
    name = "absl-synchronization",
    version = "20240722.0",
    license = "Apache-2.0",
    homepage = "https://abseil.io",
    description = "Abseil atomic synchronization library (Mutex, Notification, Barrier, BlockingCounter)",
    source = {
        url = "https://codeload.github.com/abseil/abseil-cpp/tar.gz/refs/tags/20240722.0",
        strip = 1,
    },
    dependencies = { "absl-base", "absl-time", "absl-debugging" },
    cmake = {
        generator = "Ninja",
        defines = function(ctx)
            local f = triplet.facts()
            return {
                ABSL_INTERNAL_AT_LEAST_CXX17 = flag(f.cxx17_capable),
                ABSL_INTERNAL_AT_LEAST_CXX20 = flag(f.cxx20_capable),
            }
        end,
    },
    post_install = function(ctx)
        -- Isolate prefix: keep ONLY absl-synchronization's own libraries and include/absl/synchronization headers
        local keep = { ["libabsl_synchronization.a"] = true, ["libabsl_synchronization.so"] = true, ["libabsl_graphcycles_internal.a"] = true, ["libabsl_graphcycles_internal.so"] = true, ["libabsl_kernel_timeout_internal.a"] = true, ["libabsl_kernel_timeout_internal.so"] = true }
        local libdir = util.join(ctx.prefix, "lib")
        for _, f in ipairs(fs.listdir(libdir) or {}) do
            local base = f:gsub("%.so%..*$", ".so")
            if (f:match("^libabsl_.*%.a$") or f:match("^libabsl_.*%.so")) and not keep[base] then
                fs.rm(util.join(libdir, f))
            end
        end
        for _, h in ipairs({ "meta", "algorithm", "memory", "cleanup", "utility", "functional", "base", "numeric", "types", "strings", "time", "crc", "debugging", "profiling", "hash", "container", "random", "status", "flags", "log" }) do
            fs.rm(util.join(ctx.prefix, "include", "absl", h))
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "absl_synchronization", "absl_graphcycles_internal", "absl_kernel_timeout_internal" },
        binaries = {},
    },
}
