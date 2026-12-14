return {
    build = function(ctx)
        local util = require("gcpkg.util")
        local curlDep = ctx.dep("ports/curl/libcurl")
        local includes, libdirs, libs, rpaths = {}, {}, {}, {}
        local seenInc, seenLd, seenRp = {}, {}, {}

        local function add_dep_artifacts(m)
            if not m then return end
            for _, d in ipairs(m.includes or {}) do
                if d ~= "" and not seenInc[d] then seenInc[d] = true; includes[#includes + 1] = d end
            end
            for _, d in ipairs(m.libdirs or {}) do
                if d ~= "" and not seenLd[d] then seenLd[d] = true; libdirs[#libdirs + 1] = d end
            end
            for _, l in ipairs(m.libs or {}) do
                if l ~= "" then libs[#libs + 1] = l end
            end
            if m.scope == "store" and m.key and m.key ~= "" and #(m.libdirs or {}) > 0 then
                local base = (ctx.target_facts and ctx.target_facts.os == "macos") and "@loader_path" or "$ORIGIN"
                local rp = base .. "/../../../" .. tostring(m.key) .. "/lib"
                if not seenRp[rp] then seenRp[rp] = true; rpaths[#rpaths + 1] = rp end
            end
        end

        -- Collect transitive runtime link dependencies in reverse topological order
        -- (dependents first, base libraries like crypto/zlib last) so static AND shared builds link cleanly.
        add_dep_artifacts(curlDep)
        local allDeps = ctx.deps() or {}
        for i = #allDeps, 1, -1 do
            local m = allDeps[i]
            if m and (not curlDep or m.key ~= curlDep.key) and m.exports_link_artifacts ~= false then
                add_dep_artifacts(m)
            end
        end
        if #libs == 0 then libs = { "curl" } end
        if not (ctx.target_facts and ctx.target_facts.os == "windows") then
            libs[#libs + 1] = "pthread"
            if not (ctx.target_facts and ctx.target_facts.os == "macos") then
                libs[#libs + 1] = "dl"
            end
        end

        ctx.compile_native_plugin({
            name = "gcpkg_libcurl",
            sources = { util.join(ctx.port_dir, "src", "libcurl_plugin.c") },
            includes = includes,
            libdirs = libdirs,
            libs = libs,
            rpaths = rpaths,
            abi_mode = "gcpkg_vtable",
            symbol = "gcpkg_plugin_entry",
            thread_safe = true,
            isolation = "subprocess",
        })
        ctx.install_plugin_files({
            { src = "plugin.lua", dst = "plugin.lua" },
        })
    end,

    formal_install = function(ctx)
        if ctx.intent and ctx.intent.record then
            ctx.intent.record("compile_native_plugin", {
                name = "gcpkg_libcurl",
                source = "src/libcurl_plugin.c",
                abi_mode = "gcpkg_vtable",
                isolation = "subprocess",
            })
        end
        return {
            plugin_entry = "share/gcpkg/plugin.lua",
        }
    end,
}
