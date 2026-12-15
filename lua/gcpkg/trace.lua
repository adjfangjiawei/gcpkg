-- gcpkg.trace -- Real-time microkernel step/phase tracer & live process-tree CPU monitor.
-- Pure OS telemetry + generic lifecycle step instrumentation (100% Red Line 1 compliant).
local sys = gcpkg.sys
local M = {}

function M.configure(opts)
    opts = opts or {}
    if not (sys and type(sys.trace_configure) == "function") then return end
    local enabled = (opts.enabled == true)
    local intervalMs = tonumber(opts.interval_ms) or 1000
    local verbose = (opts.verbose == true)
    local jsonl = tostring(opts.jsonl or "")
    sys.trace_configure(enabled, intervalMs, verbose, jsonl)
end

function M.is_enabled()
    if sys and type(sys.trace_is_enabled) == "function" then
        return sys.trace_is_enabled()
    end
    return false
end

function M.cpu_usage()
    if sys and type(sys.cpu_usage) == "function" then
        return sys.cpu_usage()
    end
    return { tree_cpu_pct = 0, self_cpu_pct = 0, child_cpu_pct = 0, live_children = 0, rss_mb = 0, uptime_ms = 0 }
end

function M.start(slot, node, phase, detail)
    if sys and type(sys.trace_start) == "function" then
        sys.trace_start(tostring(slot), tostring(node), tostring(phase or "run"), tostring(detail or ""))
    end
end

function M.phase(slot, phase, detail)
    if sys and type(sys.trace_phase) == "function" then
        sys.trace_phase(tostring(slot), tostring(phase), tostring(detail or ""))
    end
end

function M.detail(detail)
    if sys and type(sys.trace_detail) == "function" then
        sys.trace_detail(tostring(detail or ""))
    end
end

function M.finish(slot, status)
    if sys and type(sys.trace_end) == "function" then
        return sys.trace_end(tostring(slot), tostring(status or "ok"))
    end
    return 0, 0
end

function M.set_progress(done, total)
    if sys and type(sys.trace_progress) == "function" then
        sys.trace_progress(tonumber(done) or -1, tonumber(total) or -1)
    end
end

function M.inc_done()
    if sys and type(sys.trace_inc_done) == "function" then
        return sys.trace_inc_done()
    end
    return 0
end

function M.stop()
    if sys and type(sys.trace_configure) == "function" then
        sys.trace_configure(false, 1000, false, "")
    end
end

return M
