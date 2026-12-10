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
    dependencies = { "absl-meta" },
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
            local base = f:gsub("%.so%..*$", ".so")
            if (f:match("^libabsl_.*%.a$") or f:match("^libabsl_.*%.so")) and not keep[base] then
                fs.rm(util.join(libdir, f))
            end
        end
        for _, h in ipairs({ "meta", "algorithm", "memory", "cleanup", "utility", "functional", "numeric", "types", "strings", "time", "crc", "debugging", "synchronization", "profiling", "hash", "container", "random", "status", "flags", "log" }) do
            fs.rm(util.join(ctx.prefix, "include", "absl", h))
        end
        local pcdir = util.join(libdir, "pkgconfig")
        local keepPc = {
            ["absl_base.pc"] = true, ["absl_base_internal.pc"] = true, ["absl_config.pc"] = true,
            ["absl_core_headers.pc"] = true, ["absl_dynamic_annotations.pc"] = true,
            ["absl_endian.pc"] = true, ["absl_errno_saver.pc"] = true, ["absl_fast_type_id.pc"] = true,
            ["absl_log_severity.pc"] = true, ["absl_malloc_internal.pc"] = true,
            ["absl_no_destructor.pc"] = true, ["absl_nullability.pc"] = true,
            ["absl_prefetch.pc"] = true, ["absl_raw_logging_internal.pc"] = true,
            ["absl_spinlock_wait.pc"] = true, ["absl_strerror.pc"] = true,
            ["absl_throw_delegate.pc"] = true, ["absl_atomic_hook.pc"] = true,
        }
        for _, f in ipairs(fs.listdir(pcdir) or {}) do
            if f:match("^absl_.*%.pc$") and not keepPc[f] then
                fs.rm(util.join(pcdir, f))
            end
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "absl_base", "absl_raw_logging_internal", "absl_log_severity", "absl_spinlock_wait", "absl_malloc_internal", "absl_throw_delegate" },
        binaries = {},
    },
}
