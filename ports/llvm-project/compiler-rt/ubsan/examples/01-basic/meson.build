project('llvm_project_compiler_rt_ubsan_01_basic', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('llvm-project-compiler-rt-ubsan', required: false),
]
executable('llvm_project_compiler_rt_ubsan_01_basic', ['src/main.c'], dependencies: deps, install: true)
