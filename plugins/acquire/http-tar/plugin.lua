-- Convenience HTTP+Tar Source-Acquire Aggregator Plugin (Boundary #75 / Section 0.2 #8).
-- Re-exports `plugins/acquire/source-acquire` so port `modes.source.build_dependencies`
-- can declare a single explicit dependency `plugins/acquire/http-tar` while remaining
-- 100% static and swappable via `--provider @http=... --provider @container:tar=...`!
return {
    init = function(scope, _)
        local sa = scope:use("plugins/acquire/source-acquire")
        return { api = sa }
    end,
}
