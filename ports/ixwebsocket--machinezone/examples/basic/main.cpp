#include <iostream>
#include <ixwebsocket/IXWebSocket.h>

int main() {
    ix::WebSocket ws;
    ws.setUrl("wss://example.com/ws");
    std::cout << "ixwebsocket url=" << ws.getUrl() << "\n";
    return 0;
}
