project('abseil_types_demo', 'cpp', default_options: ['cpp_std=c++17'])
deps = [
  dependency('absl_span'),
  dependency('absl_optional'),
  dependency('absl_variant'),
]
executable('abseil_types_demo', 'src/main.cpp', dependencies: deps, install: true)
