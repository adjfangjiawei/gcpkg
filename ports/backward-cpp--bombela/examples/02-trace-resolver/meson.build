project('backward_cpp_02_trace_resolver', 'cpp', default_options: ['cpp_std=c++17'])
deps = [
  dependency('backward-cpp'),
]
cc = meson.get_compiler('cpp')
deps += [cc.find_library('dl', required: false)]
executable('backward_cpp_02_trace_resolver', ['src/main.cpp'], dependencies: deps, install: true)
