// memory.h
// Flat byte-addressable memory model shared by the testbenches, plus a loader
// for the Verilog hex images produced by `riscv64-elf-objcopy -O verilog`.
//
// The same image is loaded into both this model (which backs the DUT's memory
// ports) and the golden ISS, so the two start from identical state. Stores are
// applied here with a 4-bit byte-enable, matching the core's data port.

#ifndef RV32I_TB_MEMORY_H
#define RV32I_TB_MEMORY_H

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>
#include <string>

namespace tb {

class Memory {
 public:
  explicit Memory(uint32_t bytes) : data_(bytes, 0u) {}

  uint32_t size_bytes() const { return static_cast<uint32_t>(data_.size()); }

  uint32_t read_word(uint32_t addr) const {
    addr &= ~3u;
    check(addr);
    uint32_t w;
    std::memcpy(&w, &data_[addr], 4);  // host is little-endian (Apple Silicon)
    return w;
  }

  // Byte-enabled word write (wstrb bit i enables byte i).
  void write_word(uint32_t addr, uint32_t wdata, uint8_t wstrb) {
    addr &= ~3u;
    check(addr);
    for (int i = 0; i < 4; ++i) {
      if (wstrb & (1u << i)) {
        data_[addr + i] = static_cast<uint8_t>(wdata >> (8 * i));
      }
    }
  }

  // Direct byte poke (used by the loader).
  void poke(uint32_t addr, uint8_t b) {
    check(addr);
    data_[addr] = b;
  }

  // Load a Verilog hex file (objcopy -O verilog): lines of "@ADDR" set the
  // current byte address; whitespace-separated hex bytes are stored in order.
  bool load_verilog_hex(const std::string& path) {
    std::FILE* f = std::fopen(path.c_str(), "r");
    if (!f) {
      std::fprintf(stderr, "[mem] cannot open hex '%s'\n", path.c_str());
      return false;
    }
    uint32_t addr = 0;
    char tok[64];
    while (std::fscanf(f, "%63s", tok) == 1) {
      if (tok[0] == '@') {
        addr = static_cast<uint32_t>(std::strtoul(tok + 1, nullptr, 16));
      } else {
        unsigned byte = static_cast<unsigned>(std::strtoul(tok, nullptr, 16));
        poke(addr, static_cast<uint8_t>(byte));
        ++addr;
      }
    }
    std::fclose(f);
    return true;
  }

 private:
  std::vector<uint8_t> data_;

  void check(uint32_t addr) const {
    if (addr + 3 >= data_.size()) {
      std::fprintf(stderr, "[mem] OOB access at 0x%08x (size 0x%zx)\n", addr,
                   data_.size());
      std::abort();
    }
  }
};

}  // namespace tb

#endif  // RV32I_TB_MEMORY_H
