-- Independent gcpkg workspace build script for cert-san-policy-verifier
return function(ctx)
  local cc = ctx.toolchain("cxx")
  return cc:link_executable({
    name = "cert-san-policy-verifier",
    sources = { "src/main.cpp" },
    std = "c++20",
    warnings = { "all", "extra" },
    deps = {
      ctx.dep("ports/curl/vtls-hostcheck"),
      ctx.dep("ports/cli11--cliutils"),
      ctx.dep("ports/nlohmann-json--nlohmann"),
      ctx.dep("ports/fmt--fmtlib/format"),
      ctx.dep("ports/yaml-cpp--jbeder"),
      ctx.dep("ports/tabulate--p-ranav"),
    },
    output = "bin/cert-san-policy-verifier",
  })
end
