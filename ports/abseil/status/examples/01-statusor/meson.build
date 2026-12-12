project('abseil_status_demo', 'cpp', default_options: ['cpp_std=c++17'])
deps = [
  dependency('absl_status'),
  dependency('absl_statusor'),
]
executable('abseil_status_demo', 'src/main.cpp', dependencies: deps, install: true)
