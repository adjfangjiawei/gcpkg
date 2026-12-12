project('backward_cpp_01_stacktrace_print', 'cpp', default_options: ['cpp_std=c++17'])
deps = [
  dependency('backward-cpp'),
]
cc = meson.get_compiler('cpp')
deps += [cc.find_library('dl', required: false)]
executable('backward_cpp_01_stacktrace_print', ['src/main.cpp'], dependencies: deps, install: true)
