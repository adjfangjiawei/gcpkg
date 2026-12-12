project('abseil_log_demo', 'cpp', default_options: ['cpp_std=c++17'])
deps = [
  dependency('absl_log'),
  dependency('absl_log_initialize'),
]
executable('abseil_log_demo', 'src/main.cpp', dependencies: deps, install: true)
