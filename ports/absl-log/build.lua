-- absl-log 20240722.0 -- atomic Abseil log component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local triplet = require("gcpkg.triplet")

local function flag(v)
    local s = triplet.scalar(v)
    return (s ~= "" and s ~= "0") and "TRUE" or "FALSE"
end

return recipe.cmake {
    name = "absl-log",
    version = "20240722.0",
    license = "Apache-2.0",
    homepage = "https://abseil.io",
    description = "Abseil atomic structured logging library (ABSL_LOG, ABSL_CHECK, ABSL_VLOG)",
    source = {
        url = "https://codeload.github.com/abseil/abseil-cpp/tar.gz/refs/tags/20240722.0",
        strip = 1,
    },
    dependencies = { "absl-base", "absl-strings", "absl-time", "absl-synchronization", "absl-status", "absl-flags" },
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
        -- Isolate prefix: keep ONLY absl-log's own libraries and include/absl/log headers
        local keep = { ["libabsl_log_internal_check_op.a"] = true, ["libabsl_log_internal_check_op.so"] = true, ["libabsl_log_internal_conditions.a"] = true, ["libabsl_log_internal_conditions.so"] = true, ["libabsl_log_internal_format.a"] = true, ["libabsl_log_internal_format.so"] = true, ["libabsl_log_internal_globals.a"] = true, ["libabsl_log_internal_globals.so"] = true, ["libabsl_log_internal_log_sink_set.a"] = true, ["libabsl_log_internal_log_sink_set.so"] = true, ["libabsl_log_internal_message.a"] = true, ["libabsl_log_internal_message.so"] = true, ["libabsl_log_internal_nullguard.a"] = true, ["libabsl_log_internal_nullguard.so"] = true, ["libabsl_log_internal_proto.a"] = true, ["libabsl_log_internal_proto.so"] = true, ["libabsl_log_globals.a"] = true, ["libabsl_log_globals.so"] = true, ["libabsl_log_initialize.a"] = true, ["libabsl_log_initialize.so"] = true, ["libabsl_log_sink.a"] = true, ["libabsl_log_sink.so"] = true, ["libabsl_log_entry.a"] = true, ["libabsl_log_entry.so"] = true, ["libabsl_die_if_null.a"] = true, ["libabsl_die_if_null.so"] = true, ["libabsl_vlog_config_internal.a"] = true, ["libabsl_vlog_config_internal.so"] = true }
        local libdir = util.join(ctx.prefix, "lib")
        for _, f in ipairs(fs.listdir(libdir) or {}) do
            local base = f:gsub("%.so%..*$", ".so")
            if (f:match("^libabsl_.*%.a$") or f:match("^libabsl_.*%.so")) and not keep[base] then
                fs.rm(util.join(libdir, f))
            end
        end
        for _, h in ipairs({ "meta", "algorithm", "memory", "cleanup", "utility", "functional", "base", "numeric", "types", "strings", "time", "crc", "debugging", "synchronization", "profiling", "hash", "container", "random", "status", "flags" }) do
            fs.rm(util.join(ctx.prefix, "include", "absl", h))
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "absl_log_internal_check_op", "absl_log_internal_conditions", "absl_log_internal_format", "absl_log_internal_globals", "absl_log_internal_log_sink_set", "absl_log_internal_message", "absl_log_internal_nullguard", "absl_log_internal_proto", "absl_log_globals", "absl_log_initialize", "absl_log_sink", "absl_log_entry", "absl_die_if_null", "absl_vlog_config_internal" },
        binaries = {},
    },
}
