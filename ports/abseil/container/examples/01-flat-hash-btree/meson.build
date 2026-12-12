project('abseil_container_demo', 'cpp', default_options: ['cpp_std=c++17'])
deps = [
  dependency('absl_flat_hash_map'),
  dependency('absl_btree'),
]
executable('abseil_container_demo', 'src/main.cpp', dependencies: deps, install: true)
