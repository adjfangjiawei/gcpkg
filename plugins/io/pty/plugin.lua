-- Native Pseudo-Terminal Plugin (`plugins/io/pty`) (Boundaries #72, #75).
-- Delegates all OS-specific PTY syscalls to its compiled `gcpkg_vtable` native library.
return {
    init = function(scope, manifest)
        local native = nil
        local function load_native()
            if not native then
                native = scope:plugin(manifest.key)
            end
            return native
        end

        local api = {
            open = function(argv, opts)
                opts = opts or {}
                local mod = load_native()
                return mod.open(argv, opts.cols or 120, opts.rows or 40, opts.cwd or "")
            end,
            read = function(handle, timeoutMs)
                return load_native().read(handle, timeoutMs or 50)
            end,
            write = function(handle, data)
                return load_native().write(handle, tostring(data or ""))
            end,
            resize = function(handle, cols, rows)
                return load_native().resize(handle, cols, rows)
            end,
            close = function(handle)
                return load_native().close(handle)
            end,
        }
        return {
            api = api,
            services = {
                io = { pty = { name = "pty", impl = api, priority = 10 } },
            },
        }
    end,
}
