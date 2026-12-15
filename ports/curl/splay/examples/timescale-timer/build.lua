-- Independent gcpkg workspace build script for timescale-timer
return function(ctx)
  local cc = ctx.toolchain("cxx")
  return cc:link_executable({
    name = "timescale-timer",
    sources = { "src/timer.cpp", "src/main.cpp" },
    std = "c++20",
    warnings = { "all", "extra" },
    deps = {
      ctx.dep("ports/curl/splay"),
      ctx.dep("ports/curl/timeval"),
      ctx.dep("ports/nlohmann-json--nlohmann"),
      ctx.dep("ports/fmt--fmtlib/format"),
    },
    output = "bin/timescale-timer",
  })
end
