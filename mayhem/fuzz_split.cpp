// Fuzz harness for fer::utils::stringDelim (include/Utils.hpp) — the string
// splitting helper used by the module-path and FERAL_PATHS parsing in the VM.
// Preserved from the original integration (target `split`), updated to the
// current upstream API (namespace fer::utils).
#include <stdint.h>
#include <stddef.h>
#include <string>

#include <fuzzer/FuzzedDataProvider.h>
#include "Utils.hpp"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
    FuzzedDataProvider provider(data, size);
    std::string str = provider.ConsumeRandomLengthString();
    auto vec = provider.ConsumeBytes<char>(1);
    if(vec.size() == 0) return 0;
    std::string delim_str(1, vec.at(0));

    fer::utils::stringDelim(str, delim_str);

    return 0;
}
