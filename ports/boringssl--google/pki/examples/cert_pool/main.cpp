#include <openssl/pki/verify.h>
#include <iostream>

int main() {
    bssl::CertPool pool;
    bssl::CertificateVerifyOptions opts;
    opts.key_purpose = bssl::CertificateVerifyOptions::KeyPurpose::SERVER_AUTH;
    std::cout << "boringssl-pki ok purpose=" << static_cast<int>(opts.key_purpose) << "\n";
    return 0;
}
