project('abseil_debugging_demo', 'cpp', default_options: ['cpp_std=c++17'])
deps = [
  dependency('absl_stacktrace'),
  dependency('absl_symbolize'),
]
executable('abseil_debugging_demo', 'src/main.cpp', dependencies: deps, install: true)
