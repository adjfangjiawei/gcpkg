project('protobuf_umbrella_demo', 'cpp', default_options: ['cpp_std=c++17'])
deps = [
  dependency('protoc'),
  dependency('protobuf'),
]
executable('protobuf_umbrella_demo', 'src/main.cpp', dependencies: deps, install: true)
