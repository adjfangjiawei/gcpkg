-- Independent gcpkg workspace build script for stream-backpressure-sim
return function(ctx)
  local cc = ctx.toolchain("cxx")
  return cc:link_executable({
    name = "stream-backpressure-sim",
    sources = { "src/main.cpp" },
    std = "c++20",
    warnings = { "all", "extra" },
    deps = {
      ctx.dep("ports/curl/bufq"),
      ctx.dep("ports/zlib--madler/crc32"),
      ctx.dep("ports/boost--boostorg/endian"),
      ctx.dep("ports/folly--facebook"),
      ctx.dep("ports/cli11--cliutils"),
      ctx.dep("ports/nlohmann-json--nlohmann"),
      ctx.dep("ports/fmt--fmtlib/format"),
      ctx.dep("ports/tabulate--p-ranav"),
    },
    output = "bin/stream-backpressure-sim",
  })
end
