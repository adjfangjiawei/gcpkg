-- chromium-components-leveldb-proto -- fine-grained atomic Chromium component (//components/leveldb_proto:leveldb_proto).
return {
    name = "chromium/components/leveldb-proto",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/leveldb_proto: Typed protobuf persistence over LevelDB",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "leveldb--google", "protobuf-lite--protocolbuffers" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/leveldb_proto:leveldb_proto",
            header_dirs = { "components/leveldb_proto" },
            lib_names = { "leveldb_proto" },
        })
    end,
}
