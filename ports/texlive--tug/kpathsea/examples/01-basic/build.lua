local cc = require("gcpkg.build.cc")
return {
    name = "kpathsea-example",
    dependencies = { "texlive--tug/kpathsea" },
    build = function(ctx)
        cc.compile_and_link(ctx, {
            sources = { "src/main.c" },
            output = "kpathsea_example",
            lang = "c",
        })
    end,
}
