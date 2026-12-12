project('concurrentqueue_01_mpmc_lockfree_queue', 'cpp', default_options: ['cpp_std=c++17'])
deps = [
  dependency('concurrentqueue'),
]
cpp = meson.get_compiler('cpp')
deps += [cpp.find_library('pthread', required: false)]
executable('concurrentqueue_01_mpmc_lockfree_queue', ['src/main.cpp'], dependencies: deps, install: true)
