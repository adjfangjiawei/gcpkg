project('lapack_blas_01_basic', 'cpp', default_options: ['cpp_std=c++17'])
deps = [
  dependency('lapack-blas', required: false),
]
executable('lapack_blas_01_basic', ['src/main.cpp'], dependencies: deps, install: true)
