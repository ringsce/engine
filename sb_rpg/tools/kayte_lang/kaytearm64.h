#pragma once

/*
 * KayteArm64.h
 * Converted from KayteArm64.pas (Free Pascal) to C++.
 *
 * Declares the ARM64 native-code compiler interface for the Kayte VM.
 * Only compiled on macOS aarch64 (matches Pascal {$IFDEF DARWIN}/{$IFDEF CPUAARCH64}).
 *
 * Build the C side first:
 *   clang -c -O2 -std=c11 kayte_arm64_emit.c -o kayte_arm64_emit.o
 * Then link kayte_arm64_emit.o into your project.
 */

#if defined(__aarch64__) && defined(__APPLE__)

#include <cstdint>
#include <cstddef>
#include <string>
#include <vector>

// ---------------------------------------------------------------------------
// TKayteOpcode
// Mirrors: TKayteOpcode enum in Pascal (must match the C side exactly)
// ---------------------------------------------------------------------------
enum class TKayteOpcode : int32_t {
    OP_HALT         = 0x00,
    OP_NOP          = 0x01,
    OP_PUSH_INT     = 0x10,
    OP_POP          = 0x11,
    OP_DUP          = 0x12,
    OP_ADD          = 0x20,
    OP_SUB          = 0x21,
    OP_MUL          = 0x22,
    OP_DIV          = 0x23,
    OP_CMP_EQ       = 0x30,
    OP_CMP_LT       = 0x31,
    OP_CMP_GT       = 0x32,
    OP_JMP          = 0x40,
    OP_JZ           = 0x41,
    OP_JNZ          = 0x42,
    OP_CALL         = 0x50,
    OP_RET          = 0x51,
    OP_CALL_NATIVE  = 0x52,
    OP_LOAD_LOCAL   = 0x60,
    OP_STORE_LOCAL  = 0x61,
    OP_LOAD_GLOBAL  = 0x62,
    OP_STORE_GLOBAL = 0x63,
    OP_PRINT        = 0x70
};

// ---------------------------------------------------------------------------
// TKayteInsn  (packed record — mirrors kayte_insn_t on the C side)
//
//   op  : opcode as int32        (Pascal: op  : cint32)
//   pad : alignment padding      (Pascal: pad : cint32)
//   arg : immediate or offset    (Pascal: arg : cint64)
//
// __attribute__((packed)) ensures no compiler-added padding between fields,
// matching Pascal's "packed record".
// ---------------------------------------------------------------------------
struct __attribute__((packed)) TKayteInsn {
    int32_t op;   // TKayteOpcode cast to int32
    int32_t pad;  // explicit padding — keeps arg 8-byte aligned
    int64_t arg;  // immediate value or jump offset
};

static_assert(sizeof(TKayteInsn) == 16,
    "TKayteInsn must be 16 bytes to match the C-side kayte_insn_t layout");

// ---------------------------------------------------------------------------
// Convenience constructor — mirrors Pascal function MakeInsn(op, arg)
// ---------------------------------------------------------------------------
TKayteInsn makeInsn(TKayteOpcode op, int64_t arg);

// ---------------------------------------------------------------------------
// compileToMachO
// High-level wrapper around the C function kayte_compile_to_macho().
//   bytecode — vector of instructions to emit
//   output   — path for the resulting Mach-O executable
// Returns 0 on success, non-zero on failure.
// Mirrors: function CompileToMachO(const bytecode: array of TKayteInsn; ...)
// ---------------------------------------------------------------------------
int compileToMachO(const std::vector<TKayteInsn>& bytecode,
                   const std::string&              output);

#else
#  error "KayteArm64.h is only supported on macOS aarch64 (Apple Silicon)."
#endif // defined(__aarch64__) && defined(__APPLE__)