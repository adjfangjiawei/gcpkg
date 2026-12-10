-- absl-debugging 20240722.0 -- atomic Abseil debugging component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local triplet = require("gcpkg.triplet")

local function flag(v)
    local s = triplet.scalar(v)
    return (s ~= "" and s ~= "0") and "TRUE" or "FALSE"
end

return recipe.cmake {
    name = "absl-debugging",
    version = "20240722.0",
    license = "Apache-2.0",
    homepage = "https://abseil.io",
    description = "Abseil atomic debugging library (stacktrace, symbolize, failure_signal_handler)",
    source = {
        url = "https://codeload.github.com/abseil/abseil-cpp/tar.gz/refs/tags/20240722.0",
        strip = 1,
    },
    dependencies = { "absl-base", "absl-numeric", "absl-strings" },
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
        -- Isolate prefix: keep ONLY absl-debugging's own libraries and include/absl/debugging headers
        local keep = { ["libabsl_stacktrace.a"] = true, ["libabsl_stacktrace.so"] = true, ["libabsl_symbolize.a"] = true, ["libabsl_symbolize.so"] = true, ["libabsl_debugging_internal.a"] = true, ["libabsl_debugging_internal.so"] = true, ["libabsl_demangle_internal.a"] = true, ["libabsl_demangle_internal.so"] = true, ["libabsl_examine_stack.a"] = true, ["libabsl_examine_stack.so"] = true, ["libabsl_failure_signal_handler.a"] = true, ["libabsl_failure_signal_handler.so"] = true }
        local libdir = util.join(ctx.prefix, "lib")
        for _, f in ipairs(fs.listdir(libdir) or {}) do
            local base = f:gsub("%.so%..*$", ".so")
            if (f:match("^libabsl_.*%.a$") or f:match("^libabsl_.*%.so")) and not keep[base] then
                fs.rm(util.join(libdir, f))
            end
        end
        for _, h in ipairs({ "meta", "algorithm", "memory", "cleanup", "utility", "functional", "base", "numeric", "types", "strings", "time", "crc", "synchronization", "profiling", "hash", "container", "random", "status", "flags", "log" }) do
            fs.rm(util.join(ctx.prefix, "include", "absl", h))
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "absl_stacktrace", "absl_symbolize", "absl_debugging_internal", "absl_demangle_internal", "absl_examine_stack", "absl_failure_signal_handler" },
        binaries = {},
    },
}
