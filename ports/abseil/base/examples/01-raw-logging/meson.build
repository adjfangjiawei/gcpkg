project('abseil_base_demo', 'cpp', default_options: ['cpp_std=c++17'])
deps = [
  dependency('absl_base'),
  dependency('absl_raw_logging_internal'),
]
executable('abseil_base_demo', 'src/main.cpp', dependencies: deps, install: true)
