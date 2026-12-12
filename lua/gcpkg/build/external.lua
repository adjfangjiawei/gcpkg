-- Thin microkernel shim delegating to port `external-sdk/build-rules` (`ports/build-systems.yaml`).
return require("gcpkg.build_rules").load("external")
