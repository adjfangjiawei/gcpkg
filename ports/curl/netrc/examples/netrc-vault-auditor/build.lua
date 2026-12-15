-- Independent gcpkg workspace build script for netrc-vault-auditor
return function(ctx)
  local cc = ctx.toolchain("cxx")
  return cc:link_executable({
    name = "netrc-vault-auditor",
    sources = { "src/main.cpp" },
    std = "c++20",
    warnings = { "all", "extra" },
    deps = {
      ctx.dep("ports/curl/netrc"),
      ctx.dep("ports/curl/crypto-sha256"),
      ctx.dep("ports/cli11--cliutils"),
      ctx.dep("ports/nlohmann-json--nlohmann"),
      ctx.dep("ports/fmt--fmtlib/format"),
    },
    output = "bin/netrc-vault-auditor",
  })
end
