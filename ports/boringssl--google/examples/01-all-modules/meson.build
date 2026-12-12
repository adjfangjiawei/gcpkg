project('boringssl_umbrella_demo', 'cpp', default_options: ['cpp_std=c++17'])
deps = [
  dependency('boringssl_decrepit'),
  dependency('boringssl_pki'),
  dependency('boringssl_ssl'),
  dependency('boringssl_crypto'),
]
executable('boringssl_umbrella_demo', 'src/main.cpp', dependencies: deps, install: true)
