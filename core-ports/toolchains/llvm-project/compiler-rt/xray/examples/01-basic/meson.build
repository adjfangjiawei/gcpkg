project('llvm_project_compiler_rt_xray_01_basic', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('llvm-project-compiler-rt-xray', required: false),
]
executable('llvm_project_compiler_rt_xray_01_basic', ['src/main.c'], dependencies: deps, install: true)
