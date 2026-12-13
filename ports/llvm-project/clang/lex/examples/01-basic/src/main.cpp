#include <clang/Basic/LangOptions.h>
#include <clang/Basic/SourceLocation.h>
#include <clang/Lex/Lexer.h>
#include <clang/Lex/Token.h>
#include <cassert>
#include <cstdio>
#include <vector>

int main() {
    const char *src = "int answer = 42;";
    clang::LangOptions langOpts;
    langOpts.CPlusPlus = 1;
    clang::Lexer lex(clang::SourceLocation(), langOpts, src, src, src + std::char_traits<char>::length(src));
    std::vector<clang::tok::TokenKind> kinds;
    clang::Token tok;
    while (!lex.LexFromRawLexer(tok)) {
        kinds.push_back(tok.getKind());
    }
    assert(kinds.size() == 5);
    assert(kinds[0] == clang::tok::raw_identifier);
    assert(kinds[1] == clang::tok::raw_identifier);
    assert(kinds[2] == clang::tok::equal);
    assert(kinds[3] == clang::tok::numeric_constant);
    assert(kinds[4] == clang::tok::semi);
    std::printf("clang::Lexer tokenized %zu tokens cleanly\n", kinds.size());
    return 0;
}
