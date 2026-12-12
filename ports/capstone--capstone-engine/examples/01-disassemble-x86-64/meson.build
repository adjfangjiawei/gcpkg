project('capstone_01_disassemble_x86_64', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('capstone', required: false),
]
executable('capstone_01_disassemble_x86_64', ['src/main.c'], dependencies: deps, install: true)
