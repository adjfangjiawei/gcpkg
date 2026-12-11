#include <Poco/Net/SocketAddress.h>
#include <Poco/Net/HTTPRequest.h>
#include <iostream>

int main() {
    Poco::Net::SocketAddress addr("127.0.0.1", 8080);
    Poco::Net::HTTPRequest req(Poco::Net::HTTPRequest::HTTP_GET, "/health");
    req.setHost("localhost");
    std::cout << "poco-net addr=" << addr.toString() << " uri=" << req.getURI() << "\n";
    return (addr.port() == 8080 && req.getURI() == "/health") ? 0 : 1;
}
