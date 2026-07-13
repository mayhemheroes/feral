// In-process libFuzzer harness for the `feral` target: drive the Feral front-end (lexer +
// recursive-descent parser) over the fuzz input treated as Feral source code.
//
// The original `feral` target was a raw file-input CLI (`/feral @@`) that read 0 edges: Mayhem
// could not derive coverage from the un-harnessed interpreter binary (dynamic analysis failed with
// 0 tests). Per the porting guidance, an unfuzzable file-input CLI is converted to an in-process
// libFuzzer harness over the SAME code path — here lex::tokenize + ast::parse, the interpreter's
// tokeniser and full expression/statement parser. Running the VM is deliberately NOT done: it would
// execute arbitrary attacker-controlled Feral programs (os.exec, exit(), unbounded loops), which is
// unsafe and non-deterministic for in-process fuzzing; the lexer+parser are the real parsing surface.
#include <cstddef>
#include <cstdint>
#include <string>

#include "AST/Parser.hpp"
#include "Allocator.hpp"
#include "Lexer.hpp"

using namespace fer;

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
    // One pool reused across iterations; the ManagedLists below free back into it each run.
    static MemoryManager mem("FuzzMem");

    // Feed a std::string (NUL-terminated), matching how the interpreter reads source via
    // File::readFile -> String: the lexer legitimately peeks data[len] (the terminating NUL) on an
    // unterminated quote/operator, which is in-bounds for a String but would be a spurious 1-byte
    // over-read past a bare fuzzer buffer.
    std::string src(reinterpret_cast<const char *>(data), size);

    ManagedList tokens(mem, "TokensList");
    if(!lex::tokenize(0, "<fuzz>", src, tokens)) return 0;

    ManagedList astallocator(mem, "AST");
    ast::Stmt *ptree = nullptr;
    ast::parse(astallocator, tokens, ptree, false);

    return 0;
}
