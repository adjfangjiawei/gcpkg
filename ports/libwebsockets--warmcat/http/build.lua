return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "http",
    lib_name = "lws_http",
    sources = function(ctx)
        local list = {
            "lib/roles/http/header.c",
            "lib/roles/http/date.c",
            "lib/roles/http/parsers.c",
            "lib/roles/http/client/client-http.c",
            "lib/roles/http/server/server.c",
            "lib/roles/http/server/lws-spa.c",
            "lib/roles/h1/ops-h1.c",
        }
        if (type(ctx.has_feature) ~= "function") or ctx.has_feature("http2") then
            list[#list + 1] = "lib/roles/h2/http2.c"
            list[#list + 1] = "lib/roles/h2/hpack.c"
            list[#list + 1] = "lib/roles/h2/ops-h2.c"
        end
        return list
    end,
})
