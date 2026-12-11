#include <sentencepiece_processor.h>
#include <cstdio>

int main() {
    sentencepiece::SentencePieceProcessor sp;
    auto st = sp.LoadFromSerializedProto("");
    std::printf("sentencepiece processor constructed (empty load ok=%d)\n", st.ok() ? 1 : 0);
    return 0;
}
