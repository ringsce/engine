/*
 * KayteArm64.cpp
 * Converted from KayteArm64.pas (Free Pascal) to C++.
 *
 * Implements the ARM64 native-code compiler wrappers for the Kayte VM.
 * Only compiled on macOS aarch64 — mirrors Pascal's:
 *   {$IFDEF DARWIN} {$IFDEF CPUAARCH64}
 *
 * Link with the pre-compiled C object:
 *   clang -c -O2 -std=c11 kayte_arm64_emit.c -o kayte_arm64_emit.o
 * Then pass kayte_arm64_emit.o to your linker alongside this translation unit.
 */

#include "KayteArm64.h"

#if defined(__aarch64__) && defined(__APPLE__)

// ---------------------------------------------------------------------------
// External C function declaration
// Mirrors: function kayte_compile_to_macho(...): cint; cdecl; external;
//
// Defined in kayte_arm64_emit.c / kayte_arm64_emit.o.
// "extern C" prevents C++ name mangling so the linker resolves the symbol
// exactly as the C translation unit exports it.
// ---------------------------------------------------------------------------
extern "C" {
    int kayte_compile_to_macho(
        const TKayteInsn* bytecode,    // PKayteInsn
        size_t            count,       // csize_t
        const char*       output_path  // PAnsiChar
    );
}

// ---------------------------------------------------------------------------
// makeInsn
// Mirrors: function MakeInsn(op: TKayteOpcode; arg: cint64): TKayteInsn;
// ---------------------------------------------------------------------------
TKayteInsn makeInsn(TKayteOpcode op, int64_t arg)
{
    TKayteInsn insn;
    insn.op  = static_cast<int32_t>(op);  // Pascal: cint32(Ord(op))
    insn.pad = 0;                          // explicit zero — matches Pascal
    insn.arg = arg;
    return insn;
}

// ---------------------------------------------------------------------------
// compileToMachO
// Mirrors: function CompileToMachO(const bytecode: array of TKayteInsn;
//                                  const output: string): Integer;
// ---------------------------------------------------------------------------
int compileToMachO(const std::vector<TKayteInsn>& bytecode,
                   const std::string&              output)
{
    // count — mirrors Pascal: count := csize_t(Length(bytecode))
    const size_t count = bytecode.size();

    // ptr — mirrors Pascal:
    //   if count > 0 then ptr := @bytecode[Low(bytecode)] else ptr := nil
    const TKayteInsn* ptr = (count > 0) ? bytecode.data() : nullptr;

    // output.c_str() produces a null-terminated C string, equivalent to
    // Pascal's PAnsiChar(AnsiString(output)).
    return kayte_compile_to_macho(ptr, count, output.c_str());
}

#endif // defined(__aarch64__) && defined(__APPLE__)