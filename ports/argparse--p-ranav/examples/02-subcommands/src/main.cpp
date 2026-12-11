#include <argparse/argparse.hpp>
#include <cassert>
#include <iostream>

int main() {
    argparse::ArgumentParser root("gitx");
    argparse::ArgumentParser commit("commit");
    commit.add_argument("-m", "--message").required();
    argparse::ArgumentParser push("push");
    push.add_argument("remote").default_value(std::string("origin"));
    root.add_subparser(commit);
    root.add_subparser(push);

    root.parse_args({"gitx", "commit", "-m", "initial"});
    assert(root.is_subcommand_used("commit"));
    assert(commit.get<std::string>("-m") == "initial");
    std::cout << "argparse subcommand commit msg=" << commit.get<std::string>("-m") << "\n";
    return 0;
}
