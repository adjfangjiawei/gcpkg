-- absl-base 20240722.0 -- atomic Abseil base component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local triplet = require("gcpkg.triplet")

local function flag(v)
    local s = triplet.scalar(v)
    return (s ~= "" and s ~= "0") and "TRUE" or "FALSE"
end

return recipe.cmake {
    name = "absl-base",
    version = "20240722.0",
    license = "Apache-2.0",
    homepage = "https://abseil.io",
    description = "Abseil atomic base library (config, spinlock, raw_logging, throw_delegate)",
    source = {
        url = "https://codeload.github.com/abseil/abseil-cpp/tar.gz/refs/tags/20240722.0",
        strip = 1,
    },
    dependencies = {  },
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
        -- Isolate prefix: keep ONLY absl-base's own libraries and include/absl/base headers
        local keep = { ["libabsl_base.a"] = true, ["libabsl_base.so"] = true, ["libabsl_raw_logging_internal.a"] = true, ["libabsl_raw_logging_internal.so"] = true, ["libabsl_log_severity.a"] = true, ["libabsl_log_severity.so"] = true, ["libabsl_spinlock_wait.a"] = true, ["libabsl_spinlock_wait.so"] = true, ["libabsl_malloc_internal.a"] = true, ["libabsl_malloc_internal.so"] = true, ["libabsl_throw_delegate.a"] = true, ["libabsl_throw_delegate.so"] = true }
        local libdir = util.join(ctx.prefix, "lib")
        for _, f in ipairs(fs.listdir(libdir) or {}) do
            if (f:match("^libabsl_.*%.a$") or f:match("^libabsl_.*%.so")) and not keep[f] then
                fs.rm(util.join(libdir, f))
            end
        end
        for _, h in ipairs({ "meta", "algorithm", "memory", "cleanup", "utility", "functional", "numeric", "types", "strings", "time", "crc", "debugging", "synchronization", "profiling", "hash", "container", "random", "status", "flags", "log" }) do
            fs.rm(util.join(ctx.prefix, "include", "absl", h))
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "absl_base", "absl_raw_logging_internal", "absl_log_severity", "absl_spinlock_wait", "absl_malloc_internal", "absl_throw_delegate" },
        binaries = {},
    },
}
