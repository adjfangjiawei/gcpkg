-- CLI example for heatshrink--atomicobject/cli (`heatshrink -e` / `-d` roundtrip).
-- Also supports: gcpkg build --cmd "sh run.sh"
local util = require("gcpkg.util")

return {
    name = "heatshrink-cli-01-cli-roundtrip",
    dependencies = { "heatshrink--atomicobject/cli" },
    build = function(ctx)
        local fs = ctx.fs
        local outDir = util.join(ctx.build_dir, "out")
        fs.mkdirs(outDir)
        local raw = util.join(outDir, "input.txt")
        local enc = util.join(outDir, "input.hs")
        local dec = util.join(outDir, "output.txt")
        local payload = string.rep("gcpkg-heatshrink-lzss-cli-roundtrip\n", 20)
        fs.write(raw, payload)

        ctx.exec({ "heatshrink", "-e", raw, enc }, { cwd = ctx.project_dir, env = ctx.env, log = ctx.log })
        ctx.exec({ "heatshrink", "-d", enc, dec }, { cwd = ctx.project_dir, env = ctx.env, log = ctx.log })

        local compData = assert(fs.read(enc))
        local restored = assert(fs.read(dec))
        assert(#compData < #payload, "expected compressed output smaller than input")
        assert(restored == payload, "decompressed payload mismatch")
        gcpkg.log.step(string.format("heatshrink CLI verified (%d -> %d -> %d bytes)", #payload, #compData, #restored))
        return {}
    end,
}
