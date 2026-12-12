-- Thin microkernel shim delegating to port `gmake--gnu/build-rules` (`ports/build-systems.yaml`).
return require("gcpkg.build_rules").load("make")
