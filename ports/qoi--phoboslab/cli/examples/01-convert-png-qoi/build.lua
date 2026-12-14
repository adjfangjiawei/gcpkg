-- CLI tool example for qoi--phoboslab/cli (`qoiconv` QOI <-> PNG roundtrip).
-- Also supports: gcpkg build --cmd "sh run.sh"
local util = require("gcpkg.util")

return {
    name = "qoi-cli-01-convert-png-qoi",
    dependencies = { "qoi--phoboslab/cli" },
    build = function(ctx)
        local fs = ctx.fs
        local outDir = util.join(ctx.build_dir, "out")
        fs.mkdirs(outDir)
        local sampleQoi = util.join(outDir, "sample.qoi")
        local samplePng = util.join(outDir, "sample.png")
        local roundtripQoi = util.join(outDir, "roundtrip.qoi")

        ctx.exec({ "python3", "src/make_sample_qoi.py", sampleQoi },
                 { cwd = ctx.project_dir, env = ctx.env, log = ctx.log })
        ctx.exec({ "qoiconv", sampleQoi, samplePng },
                 { cwd = ctx.project_dir, env = ctx.env, log = ctx.log })
        ctx.exec({ "qoiconv", samplePng, roundtripQoi },
                 { cwd = ctx.project_dir, env = ctx.env, log = ctx.log })

        local pngData = assert(fs.read(samplePng), "missing converted PNG")
        assert(pngData:sub(1, 8) == "\137PNG\r\n\026\n", "invalid PNG signature")
        local qoiData = assert(fs.read(roundtripQoi), "missing roundtrip QOI")
        assert(qoiData:sub(1, 4) == "qoif", "invalid QOI magic")

        gcpkg.log.step("qoiconv QOI -> PNG -> QOI roundtrip verified")
        return {}
    end,
}
