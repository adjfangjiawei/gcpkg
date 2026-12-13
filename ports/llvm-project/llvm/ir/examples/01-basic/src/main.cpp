#include <llvm/IR/IRBuilder.h>
#include <llvm/IR/LLVMContext.h>
#include <llvm/IR/Module.h>
#include <llvm/IR/Verifier.h>
#include <llvm/Support/raw_ostream.h>
#include <cassert>
#include <cstdio>
#include <string>

int main() {
    llvm::LLVMContext Ctx;
    llvm::Module Mod("gcpkg_ir_example", Ctx);
    auto *I32 = llvm::Type::getInt32Ty(Ctx);
    auto *FT = llvm::FunctionType::get(I32, {I32, I32}, false);
    auto *Fn = llvm::Function::Create(FT, llvm::Function::ExternalLinkage, "add", Mod);
    auto *BB = llvm::BasicBlock::Create(Ctx, "entry", Fn);
    llvm::IRBuilder<> B(BB);
    auto *Sum = B.CreateAdd(Fn->getArg(0), Fn->getArg(1), "sum");
    B.CreateRet(Sum);

    std::string errStr;
    llvm::raw_string_ostream errOs(errStr);
    bool broken = llvm::verifyModule(Mod, &errOs);
    assert(!broken && "Generated LLVM IR module failed verification");

    std::string irText;
    llvm::raw_string_ostream irOs(irText);
    Mod.print(irOs, nullptr);
    assert(irText.find("define i32 @add") != std::string::npos);
    std::printf("%s", irText.c_str());
    return 0;
}
