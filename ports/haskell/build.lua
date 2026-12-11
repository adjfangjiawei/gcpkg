-- haskell 9.12.2 -- Haskell toolchain umbrella (GHC + Cabal + build-rules).
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "haskell",
    version = "9.12.2",
    license = "BSD-3-Clause",
    homepage = "https://www.haskell.org",
    description = "Haskell toolchain umbrella (GHC compiler, Cabal CLI, and cabal build-rules)",
    dependencies = { "haskell/ghc", "haskell/cabal", "haskell/build-rules" },
}
