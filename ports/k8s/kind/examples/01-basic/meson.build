project('k8s_kind_01_basic', 'cpp', default_options: ['cpp_std=c++17'])
deps = [
  dependency('k8s-kind', required: false),
]
executable('k8s_kind_01_basic', ['src/main.cpp'], dependencies: deps, install: true)
