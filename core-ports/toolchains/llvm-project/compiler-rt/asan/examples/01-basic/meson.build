project('llvm_project_compiler_rt_asan_01_basic', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('llvm-project-compiler-rt-asan', required: false),
]
executable('llvm_project_compiler_rt_asan_01_basic', ['src/main.c'], dependencies: deps, install: true)
