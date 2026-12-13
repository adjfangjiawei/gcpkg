-- Native libarchive Extractor Plugin (Boundaries #6, #56, #57, #69, #71, #75).
-- Replaces C++ microkernel `BuiltinIO.cpp` libarchive coupling with an independent,
-- swappable native `.so` plugin providing composite `@container:*` & `@compress:*`.
return {
    init = function(scope, manifest)
        local native = nil
        local function get_native()
            if not native then native = scope:plugin(manifest.key) end
            return native
        end

        local function extract(archive, dest, strip, opts)
            opts = opts or {}
            return get_native().extract(archive, dest, strip == nil and 1 or strip, {
                extract_paths = opts.extract_paths,
                max_bytes = opts.max_bytes,
                max_files = opts.max_files,
            })
        end

        local api = { name = "libarchive", extract = extract }
        return {
            api = api,
            services = {
                extractor = { libarchive = { name = "libarchive", impl = api, priority = 10 } },
                container_tar = { libarchive = { name = "libarchive", impl = api, priority = 10 } },
                container_zip = { libarchive = { name = "libarchive", impl = api, priority = 10 } },
                container_7z = { libarchive = { name = "libarchive", impl = api, priority = 10 } },
            },
        }
    end,
}
