project('abseil_subset_features', 'cpp', default_options: ['cpp_std=c++17'])
deps = [
  dependency('absl_strings'),
  dependency('absl_cord'),
  dependency('absl_flat_hash_map'),
  dependency('absl_statusor'),
]
executable('abseil_subset_features', 'src/main.cpp', dependencies: deps, install: true)
