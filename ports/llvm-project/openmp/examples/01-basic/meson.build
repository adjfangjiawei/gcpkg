project('llvm_project_openmp_01_basic', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('llvm-project-openmp', required: false),
]
executable('llvm_project_openmp_01_basic', ['src/main.c'], dependencies: deps, install: true)
