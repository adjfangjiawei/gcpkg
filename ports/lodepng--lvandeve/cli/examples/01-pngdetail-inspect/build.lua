-- CLI example for lodepng--lvandeve/cli (`pngdetail` inspecting PNG metadata & chunks).
-- Also supports: gcpkg build --cmd "sh run.sh"
local util = require("gcpkg.util")

return {
    name = "lodepng-cli-01-pngdetail-inspect",
    dependencies = { "lodepng--lvandeve/cli" },
    build = function(ctx)
        local fs = ctx.fs
        local outDir = util.join(ctx.build_dir, "out")
        fs.mkdirs(outDir)
        local pngPath = util.join(outDir, "sample.png")
        ctx.exec({ "python3", "src/make_sample_png.py", pngPath },
                 { cwd = ctx.project_dir, env = ctx.env, log = ctx.log })
        ctx.exec({ "pngdetail", pngPath },
                 { cwd = ctx.project_dir, env = ctx.env, log = ctx.log })
        gcpkg.log.step("pngdetail CLI inspection verified")
        return {}
    end,
}
