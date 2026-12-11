return {
    name = "tar-archive_roundtrip",
    version = "0.1.0",
    dependencies = { "tar" },
    build = function(ctx)
        ctx.exec({
            "sh", "-c",
            "mkdir -p _in _out && echo 'gcpkg-tar-ok' > _in/hello.txt && tar -cf test.tar -C _in hello.txt && tar -xf test.tar -C _out && grep -qx 'gcpkg-tar-ok' _out/hello.txt && rm -rf _in _out test.tar && echo 'tar roundtrip ok'"
        }, { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("ran tar-archive_roundtrip")
        return {}
    end,
}
