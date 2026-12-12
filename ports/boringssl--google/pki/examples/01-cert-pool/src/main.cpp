#include <cassert>
#include <iostream>
#include <openssl/pki/verify.h>

int main() {
    bssl::CertPool pool;
    bssl::CertificateVerifyOptions opts;
    opts.key_purpose = bssl::CertificateVerifyOptions::KeyPurpose::SERVER_AUTH;
    assert(opts.key_purpose == bssl::CertificateVerifyOptions::KeyPurpose::SERVER_AUTH);
    std::cout << "boringssl-pki OK purpose=" << static_cast<int>(opts.key_purpose) << "\n";
    return 0;
}
