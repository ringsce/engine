/*
 * Programming language interpreter for Kreatyve Designs
 * usage, with this tool you can make custom scripts
 * to run on our own games, delivered by ringsce store
 *
 * Converted from kayte.lpr (Free Pascal / Lazarus) to C++
 */

#include <iostream>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>
#include <map>
#include <stdexcept>
#include <cstring>
#include <filesystem>
#include <algorithm>
#include <csignal>

#ifdef _WIN32
  #include <windows.h>
  #define PLATFORM_SLEEP(ms) Sleep(ms)
#else
  #include <unistd.h>
  #define PLATFORM_SLEEP(ms) usleep((ms) * 1000)
#endif

// ---------------------------------------------------------------------------
// Forward declarations for project-specific types and modules.
// These correspond to the Pascal units imported in kayte.lpr.
// Each should be defined in its own header within the ../source/ directory.
// ---------------------------------------------------------------------------
#include "../source/TokenDefs.h"
#include "../source/BytecodeTypes.h"
#include "../source/AST.h"
#include "../source/Lexer.h"
#include "../source/Parser.h"
#include "../source/Compiler.h"
#include "../source/Assembler.h"
#include "../source/VirtualMachine.h"
#include "../source/Bytecode.h"
#include "../source/TestBytecode.h"
#include "../source/XMLParser.h"
#include "../components/http/SimpleHTTPServer.h"
#include "../source/sdk.h"
#include "../source/c99.h"
#include "../source/kayte2pce.h"
#include "../source/KayteLibLoader.h"
#include "../source/c_backend.h"
#include "../kayte_compiler.h"
#include "../source/kayte_runtime.h"
#include "../source/kayte_loader.h"
#include "../source/kayte_vm.h"
#include "../source/mathlib.h"

#if defined(__aarch64__)
  #include "../source/KayteArm64.h"
#endif

namespace fs = std::filesystem;

// ---------------------------------------------------------------------------
// TCLIOptions — Command line options structure
// ---------------------------------------------------------------------------
struct TCLIOptions {
    bool        showHelp        = false;
    bool        showVersion     = false;
    bool        verbose         = false;
    bool        compileKayte   = false;
    bool        runBytecode     = false;
    bool        compileNative   = false;
    std::string inputFile;
    std::string outputFile;
    bool        startHttpServer = false;
    bool        startRepl       = false;
};

// Global options (mirrors Pascal's global var Options: TCLIOptions)
static TCLIOptions Options;

// ---------------------------------------------------------------------------
// Helper: change file extension  (Pascal ChangeFileExt)
// ---------------------------------------------------------------------------
static std::string changeFileExt(const std::string& path, const std::string& newExt)
{
    fs::path p(path);
    if (newExt.empty())
        return (p.parent_path() / p.stem()).string();
    return (p.parent_path() / (p.stem().string() + newExt)).string();
}

// ---------------------------------------------------------------------------
// TBytecodeGenerator — Handles loading and saving bytecode files
// ---------------------------------------------------------------------------
class TBytecodeGenerator {
public:
    void            saveProgramToFile(TByteCodeProgram* prog, const std::string& outputPath);
    TByteCodeProgram* loadProgramFromFile(const std::string& inputPath);
};

TByteCodeProgram* TBytecodeGenerator::loadProgramFromFile(const std::string& inputPath)
{
    TByteCodeProgram* result = new TByteCodeProgram();

    std::ifstream fs(inputPath, std::ios::binary);
    if (!fs.is_open())
        throw std::runtime_error("Cannot open file: " + inputPath);

    auto readInt32 = [&]() -> int32_t {
        int32_t v = 0;
        fs.read(reinterpret_cast<char*>(&v), sizeof(v));
        return v;
    };

    auto readString = [&](int32_t len) -> std::string {
        std::string s(static_cast<size_t>(len), '\0');
        if (len > 0)
            fs.read(&s[0], len);
        return s;
    };

    // 1. Read ProgramTitle
    {
        int32_t len = readInt32();
        result->programTitle = readString(len);
    }

    // 2. Read Instructions
    {
        int32_t len = readInt32();
        result->instructions.resize(static_cast<size_t>(len));
        if (len > 0)
            fs.read(reinterpret_cast<char*>(result->instructions.data()),
                    len * static_cast<int32_t>(sizeof(TBCInstruction)));
    }

    // 3. Read StringLiterals
    {
        int32_t len = readInt32();
        for (int32_t i = 0; i < len; ++i) {
            int32_t keyLen = readInt32();
            result->stringLiterals.push_back(readString(keyLen));
        }
    }

    // 4. Read IntegerLiterals
    {
        int32_t len = readInt32();
        result->integerLiterals.resize(static_cast<size_t>(len));
        if (len > 0)
            fs.read(reinterpret_cast<char*>(result->integerLiterals.data()),
                    len * static_cast<int32_t>(sizeof(int64_t)));
    }

    // 5. Read VariableMap
    {
        int32_t len = readInt32();
        for (int32_t i = 0; i < len; ++i) {
            int32_t keyLen = readInt32();
            std::string key = readString(keyLen);
            int32_t value = readInt32();
            result->variableMap[key] = value;
        }
    }

    // 6. Read SubroutineMap
    {
        int32_t len = readInt32();
        for (int32_t i = 0; i < len; ++i) {
            int32_t keyLen = readInt32();
            std::string key = readString(keyLen);
            int32_t value = readInt32();
            result->subroutineMap[key] = value;
        }
    }

    // 7. Read FormMap
    {
        int32_t len = readInt32();
        for (int32_t i = 0; i < len; ++i) {
            int32_t keyLen = readInt32();
            std::string key = readString(keyLen);
            int32_t value = readInt32();
            result->formMap[key] = value;
        }
    }

    return result;
}

void TBytecodeGenerator::saveProgramToFile(TByteCodeProgram* prog,
                                            const std::string& outputPath)
{
    std::ofstream fs(outputPath, std::ios::binary | std::ios::trunc);
    if (!fs.is_open())
        throw std::runtime_error("Cannot create file: " + outputPath);

    auto writeInt32 = [&](int32_t v) {
        fs.write(reinterpret_cast<const char*>(&v), sizeof(v));
    };

    auto writeString = [&](const std::string& s) {
        int32_t len = static_cast<int32_t>(s.size());
        writeInt32(len);
        if (len > 0)
            fs.write(s.data(), len);
    };

    // 1. Write ProgramTitle
    writeString(prog->programTitle);

    // 2. Write Instructions
    {
        int32_t len = static_cast<int32_t>(prog->instructions.size());
        writeInt32(len);
        if (len > 0)
            fs.write(reinterpret_cast<const char*>(prog->instructions.data()),
                     len * static_cast<int32_t>(sizeof(TBCInstruction)));
    }

    // 3. Write StringLiterals
    {
        int32_t len = static_cast<int32_t>(prog->stringLiterals.size());
        writeInt32(len);
        for (const auto& s : prog->stringLiterals)
            writeString(s);
    }

    // 4. Write IntegerLiterals
    {
        int32_t len = static_cast<int32_t>(prog->integerLiterals.size());
        writeInt32(len);
        if (len > 0)
            fs.write(reinterpret_cast<const char*>(prog->integerLiterals.data()),
                     len * static_cast<int32_t>(sizeof(int64_t)));
    }

    // 5. Write VariableMap
    {
        int32_t len = static_cast<int32_t>(prog->variableMap.size());
        writeInt32(len);
        for (const auto& [key, value] : prog->variableMap) {
            writeString(key);
            writeInt32(value);
        }
    }

    // 6. Write SubroutineMap
    {
        int32_t len = static_cast<int32_t>(prog->subroutineMap.size());
        writeInt32(len);
        for (const auto& [key, value] : prog->subroutineMap) {
            writeString(key);
            writeInt32(value);
        }
    }

    // 7. Write FormMap
    {
        int32_t len = static_cast<int32_t>(prog->formMap.size());
        writeInt32(len);
        for (const auto& [key, value] : prog->formMap) {
            writeString(key);
            writeInt32(value);
        }
    }
}

// ---------------------------------------------------------------------------
// CLI Procedures
// ---------------------------------------------------------------------------

static void showHelp()
{
    std::cout << "Kayte Language Compiler and Runtime\n";
    std::cout << "Usage: kayte [OPTIONS] [FILE]\n";
    std::cout << "\n";
    std::cout << "Options:\n";
    std::cout << "  --help           Show this help message and exit\n";
    std::cout << "  -v, --version    Show the version information and exit\n";
    std::cout << "  --verbose        Run in verbose mode\n";
    std::cout << "  --compile <file> Compile a .kayte source file to bytecode\n";
    std::cout << "  --run <file>     Run a bytecode (.bytecode) file\n";
    std::cout << "  --native <file>  Compile a .kayte source file to native ARM64 executable (macOS only)\n";
    std::cout << "  -o <file>        Specify the output file when compiling\n";
    std::cout << "  --http           Starts a simple HTTP server\n";
    std::cout << "  --repl           Start interactive REPL (Read-Eval-Print Loop)\n";
    std::cout << "\n";
    std::cout << "Examples:\n";
    std::cout << "  kayte --compile hello.kayte\n";
    std::cout << "  kayte --native hello.kayte -o hello\n";
    std::cout << "  kayte hello.kayte --native -o hello\n";
    std::cout << "  kayte --run hello.bytecode\n";
    std::cout << "  kayte --repl\n";
    std::cout << "\n";
}

static void showVersion()
{
    std::cout << "Kayte Language v0.9.0\n";
    std::cout << "Copyright (c) Pedro Dias Vicente 2024-2026\n";

#if defined(__aarch64__)
  #if defined(__APPLE__)
    std::cout << "Platform: macOS ARM64 (Apple Silicon) - Native compilation available\n";
  #elif defined(__linux__)
    std::cout << "Platform: Linux ARM64 (AArch64) - Native compilation available\n";
  #elif defined(_WIN32)
    std::cout << "Platform: Windows ARM64 - Native compilation available\n";
  #endif
#else
    std::cout << "Platform: " <<
#if defined(_WIN32)
        "Windows"
#elif defined(__APPLE__)
        "macOS"
#elif defined(__linux__)
        "Linux"
#else
        "Unknown"
#endif
        << " / " <<
#if defined(__x86_64__) || defined(_M_X64)
        "x86_64"
#elif defined(__i386__) || defined(_M_IX86)
        "x86"
#else
        "unknown-cpu"
#endif
        << "\n";
    std::cout << "Native compilation not available on this architecture\n";
#endif
}

// ---------------------------------------------------------------------------
// StartHTTPServer
// ---------------------------------------------------------------------------
static void startHTTPServer()
{
    int port = 9090;
    bool stopSignal = false;

    std::cout << "Starting Kayte HTTP server on port " << port << "...\n";

    TSimpleHTTPServer* server = nullptr;
    try {
        server = new TSimpleHTTPServer(port);
        try {
            server->startServer();
            std::cout << "Server is running. Press [Ctrl+C] to stop...\n";

            // Keep the main thread alive
            while (!stopSignal)
                PLATFORM_SLEEP(1000);
        } catch (const std::exception& e) {
            std::cout << "An error occurred while starting the server: " << e.what() << "\n";
        }
    } catch (...) {}

    if (server) {
        server->stopServer();
        delete server;
        server = nullptr;
    }
    std::cout << "Server stopped.\n";
}

// ---------------------------------------------------------------------------
// StartREPL
// ---------------------------------------------------------------------------
static void startREPL()
{
    std::cout << "Kayte REPL v0.9.0\n";
    std::cout << "Type \"exit\" or \"quit\" to leave, \"help\" for help\n";
    std::cout << "===============================================\n\n";

    int lineNumber = 1;

    while (true) {
        std::cout << "kayte[" << lineNumber << "]> ";
        std::string input;
        if (!std::getline(std::cin, input))
            break;

        // Trim whitespace
        auto ltrim = [](std::string& s) {
            s.erase(s.begin(), std::find_if(s.begin(), s.end(),
                [](unsigned char c){ return !std::isspace(c); }));
        };
        auto rtrim = [](std::string& s) {
            s.erase(std::find_if(s.rbegin(), s.rend(),
                [](unsigned char c){ return !std::isspace(c); }).base(), s.end());
        };
        ltrim(input); rtrim(input);

        // Check for exit commands
        if (input == "exit" || input == "quit") {
            std::cout << "Goodbye!\n";
            break;
        }

        // Check for help
        if (input == "help") {
            std::cout << "REPL Commands:\n";
            std::cout << "  exit, quit - Exit the REPL\n";
            std::cout << "  help       - Show this help message\n";
            std::cout << "  clear      - Clear the screen\n\n";
            std::cout << "Enter Kayte code to execute it immediately.\n";
            continue;
        }

        // Check for clear command
        if (input == "clear") {
#ifdef _WIN32
            std::cout << "\n";
#else
            std::cout << "\033[2J\033[H";
#endif
            continue;
        }

        // Skip empty lines
        if (input.empty()) {
            ++lineNumber;
            continue;
        }

        // Try to compile and execute the input
        try {
            std::vector<std::string> sourceLines = { input };

            TLexer* lexerInstance = new TLexer(sourceLines);
            try {
                TParser* parserInstance = new TParser(lexerInstance);
                try {
                    TByteCodeProgram* bytecodeProgram = parserInstance->parse();
                    try {
                        TVirtualMachine* vm = new TVirtualMachine(bytecodeProgram);
                        try {
                            vm->run();
                        } catch (...) {
                            delete vm;
                            throw;
                        }
                        delete vm;
                    } catch (...) {
                        delete bytecodeProgram;
                        throw;
                    }
                    delete bytecodeProgram;
                } catch (...) {
                    delete parserInstance;
                    throw;
                }
                delete parserInstance;
            } catch (...) {
                delete lexerInstance;
                throw;
            }
            delete lexerInstance;

        } catch (const std::exception& e) {
            std::cout << "Error: " << e.what() << "\n";
        }

        ++lineNumber;
    }
}

// ---------------------------------------------------------------------------
// CompileKayteFile
// ---------------------------------------------------------------------------
static void compileKayteFile(const std::string& inputFile,
                              const std::string& outputFile)
{
    if (!fs::exists(inputFile)) {
        std::cout << "Error: Input file not found: " << inputFile << "\n";
        return;
    }

    if (Options.verbose)
        std::cout << "Compiling " << inputFile << "...\n";

    // Load source lines
    std::vector<std::string> sourceLines;
    {
        std::ifstream ifs(inputFile);
        if (!ifs.is_open())
            throw std::runtime_error("Cannot open file: " + inputFile);
        std::string line;
        while (std::getline(ifs, line))
            sourceLines.push_back(line);
    }

    if (Options.verbose) std::cout << "Creating lexer...\n";

    TLexer* lexerInstance = new TLexer(sourceLines);
    try {
        if (Options.verbose) std::cout << "Creating parser...\n";

        TParser* parserInstance = new TParser(lexerInstance);
        try {
            if (Options.verbose) std::cout << "Parsing source code...\n";

            TByteCodeProgram* bytecodeProgram = parserInstance->parse();

            // Determine output file path
            std::string outputFilePath =
                outputFile.empty() ? changeFileExt(inputFile, ".bytecode") : outputFile;

            if (Options.verbose)
                std::cout << "Saving bytecode to " << outputFilePath << "...\n";

            TBytecodeGenerator generator;
            generator.saveProgramToFile(bytecodeProgram, outputFilePath);
            std::cout << "Compilation successful! Bytecode saved to " << outputFilePath << "\n";

            delete bytecodeProgram;

        } catch (...) {
            delete parserInstance;
            delete lexerInstance;
            throw;
        }
        delete parserInstance;
    } catch (...) {
        delete lexerInstance;
        throw;
    }
    delete lexerInstance;
}

// ---------------------------------------------------------------------------
// CompileNativeFile
// ---------------------------------------------------------------------------
static void compileNativeFile(const std::string& inputFile,
                               const std::string& outputFile)
{
#if defined(__aarch64__)

    // Determine platform name
    std::string platformName;
#if defined(__APPLE__)
    platformName = "macOS ARM64";
#elif defined(__linux__)
    platformName = "Linux ARM64";
#elif defined(_WIN32)
    platformName = "Windows ARM64";
#else
    platformName = "Unknown ARM64";
#endif

    if (!fs::exists(inputFile)) {
        std::cout << "Error: Input file not found: " << inputFile << "\n";
        return;
    }

    std::cout << "Compiling " << inputFile
              << " to native ARM64 executable (" << platformName << ")...\n";

    // Load source lines
    std::vector<std::string> sourceLines;
    try {
        if (Options.verbose) std::cout << "Loading source file...\n";

        std::ifstream ifs(inputFile);
        if (!ifs.is_open())
            throw std::runtime_error("Cannot open file: " + inputFile);
        std::string line;
        while (std::getline(ifs, line))
            sourceLines.push_back(line);

        if (Options.verbose)
            std::cout << "  Source loaded: " << sourceLines.size() << " lines\n";

        if (Options.verbose) std::cout << "Step 1/3: Parsing source code...\n";
        if (Options.verbose) std::cout << "  Creating lexer...\n";

        TLexer* lexerInstance = new TLexer(sourceLines);
        if (Options.verbose) std::cout << "  Lexer created successfully\n";

        try {
            if (Options.verbose) std::cout << "  Creating parser...\n";
            TParser* parserInstance = new TParser(lexerInstance);
            if (Options.verbose) std::cout << "  Parser created successfully\n";

            try {
                if (Options.verbose) std::cout << "  Calling parse()...\n";
                TByteCodeProgram* bytecodeProgram = parserInstance->parse();
                if (Options.verbose) std::cout << "  parse() completed\n";

                if (!bytecodeProgram) {
                    std::cout << "Error: Parser returned null bytecode program\n";
                    delete parserInstance;
                    delete lexerInstance;
                    return;
                }

                try {
                    if (Options.verbose) {
                        std::cout << "Step 2/3: Converting bytecode to native instructions...\n";
                        std::cout << "  Instruction count: "
                                  << bytecodeProgram->instructions.size() << "\n";
                    }

                    // Convert bytecode to native instructions
                    std::vector<TKayteInsn> nativeInstructions;
                    nativeInstructions.reserve(bytecodeProgram->instructions.size());

                    for (size_t i = 0; i < bytecodeProgram->instructions.size(); ++i) {
                        const TBCInstruction& insn = bytecodeProgram->instructions[i];

                        if (Options.verbose)
                            std::cout << "  Converting instruction " << i
                                      << ": OpCode=" << static_cast<int>(insn.opCode)
                                      << ", Operand1=" << insn.operand1 << "\n";

                        nativeInstructions.push_back(
                            makeInsn(static_cast<TKayteOpcode>(static_cast<int>(insn.opCode)),
                                     insn.operand1));
                    }

                    // Determine output file path
                    std::string outputFilePath;
                    if (outputFile.empty()) {
#ifdef _WIN32
                        outputFilePath = changeFileExt(inputFile, ".exe");
#else
                        outputFilePath = changeFileExt(inputFile, "");
#endif
                    } else {
                        outputFilePath = outputFile;
                    }

                    if (Options.verbose) {
                        std::cout << "Step 3/3: Generating native executable...\n";
                        std::cout << "  Platform: " << platformName << "\n";
                        std::cout << "  Output: " << outputFilePath << "\n";
                        std::cout << "  Instructions: " << nativeInstructions.size() << "\n";
                    }

                    // Compile to native format based on platform
                    int compileResult = 0;
#if defined(__APPLE__)
                    compileResult = compileToMachO(nativeInstructions, outputFilePath);
#elif defined(__linux__)
                    compileResult = compileToELF(nativeInstructions, outputFilePath);
#elif defined(_WIN32)
                    compileResult = compileToPE(nativeInstructions, outputFilePath);
#endif

                    if (compileResult == 0) {
                        std::cout << "\n";
                        std::cout << "✓ Native compilation successful!\n";
                        std::cout << "Platform: " << platformName << "\n";
                        std::cout << "Executable created: " << outputFilePath << "\n";
                        std::cout << "\n";
#ifdef _WIN32
                        std::cout << "Run with: "
                                  << fs::path(outputFilePath).filename().string() << "\n";
#else
                        std::cout << "Run with: ./"
                                  << fs::path(outputFilePath).filename().string() << "\n";
#endif
                    } else {
                        std::cout << "\n";
                        std::cout << "Error: Native compilation failed with code: "
                                  << compileResult << "\n";
                        std::cout << "The native compiler for " << platformName
                                  << " may not be fully implemented yet.\n";
#if defined(__APPLE__)
                        std::cout << "Please check kayte_arm64_emit.c for implementation details.\n";
#elif defined(__linux__)
                        std::cout << "Please check kayte_arm64_elf.c for implementation details.\n";
#elif defined(_WIN32)
                        std::cout << "Please check kayte_arm64_pe.c for implementation details.\n";
#endif
                    }

                } catch (...) {
                    if (Options.verbose) std::cout << "  Freeing BytecodeProgram...\n";
                    delete bytecodeProgram;
                    throw;
                }
                if (Options.verbose) std::cout << "  Freeing BytecodeProgram...\n";
                delete bytecodeProgram;

            } catch (...) {
                if (Options.verbose) std::cout << "  Freeing Parser...\n";
                delete parserInstance;
                throw;
            }
            if (Options.verbose) std::cout << "  Freeing Parser...\n";
            delete parserInstance;

        } catch (...) {
            if (Options.verbose) std::cout << "  Freeing Lexer...\n";
            delete lexerInstance;
            throw;
        }
        if (Options.verbose) std::cout << "  Freeing Lexer...\n";
        delete lexerInstance;

    } catch (const std::exception& e) {
        std::cout << "Error during compilation: " << typeid(e).name()
                  << ": " << e.what() << "\n";
        std::cout << "This error occurred while processing: " << inputFile << "\n";
        return;
    }

#else  // Not ARM64
    std::cout << "Error: Native compilation is only supported on ARM64 architecture.\n";
    std::cout << "Current architecture: "
#if defined(__x86_64__) || defined(_M_X64)
        "x86_64"
#elif defined(__i386__)
        "x86"
#else
        "unknown"
#endif
        "\n";
    std::cout << "Please use --compile to generate bytecode instead.\n";
#endif
}

// ---------------------------------------------------------------------------
// RunBytecodeFile
// ---------------------------------------------------------------------------
static void runBytecodeFile(const std::string& bytecodeFile)
{
    if (!fs::exists(bytecodeFile)) {
        std::cout << "Error: Bytecode file not found: " << bytecodeFile << "\n";
        return;
    }

    std::cout << "Running " << bytecodeFile << "...\n";
    try {
        TBytecodeGenerator generator;
        TByteCodeProgram* bytecodeProgram = generator.loadProgramFromFile(bytecodeFile);
        try {
            TVirtualMachine* vm = new TVirtualMachine(bytecodeProgram);
            try {
                vm->run();
                std::cout << "Execution finished.\n";
            } catch (...) {
                delete vm;
                throw;
            }
            delete vm;
        } catch (...) {
            delete bytecodeProgram;
            throw;
        }
        delete bytecodeProgram;
    } catch (const std::exception& e) {
        std::cout << "Error during execution: " << e.what() << "\n";
    }
}

// ---------------------------------------------------------------------------
// ParseArgs
// ---------------------------------------------------------------------------
static void parseArgs(int argc, char* argv[])
{
    Options.outputFile      = "";
    Options.startHttpServer = false;

    int i = 1;
    while (i < argc) {
        std::string param = argv[i];

        if (param == "--help") {
            Options.showHelp = true;
            ++i;
        } else if (param == "-v" || param == "--version") {
            Options.showVersion = true;
            ++i;
        } else if (param == "--verbose") {
            Options.verbose = true;
            ++i;
        } else if (param == "--compile") {
            Options.compileKayte = true;
            ++i;
            if (i < argc) {
                Options.inputFile = argv[i];
                ++i;
            } else {
                std::cout << "Error: Missing file path for --compile option\n";
            }
        } else if (param == "--native") {
            Options.compileNative = true;
            ++i;
            if (i < argc) {
                Options.inputFile = argv[i];
                ++i;
            } else {
                std::cout << "Error: Missing file path for --native option\n";
            }
        } else if (param == "--run") {
            Options.runBytecode = true;
            ++i;
            if (i < argc) {
                Options.inputFile = argv[i];
                ++i;
            } else {
                std::cout << "Error: Missing file path for --run option\n";
            }
        } else if (param == "--http") {
            Options.startHttpServer = true;
            ++i;
        } else if (param == "--repl") {
            Options.startRepl = true;
            ++i;
        } else if (param == "-o") {
            ++i;
            if (i < argc) {
                Options.outputFile = argv[i];
                ++i;
            } else {
                std::cout << "Error: Missing file path for -o option\n";
            }
        } else if (!param.empty() && param[0] != '-') {
            // Positional argument — treat as input file
            if (Options.inputFile.empty())
                Options.inputFile = param;
            ++i;
        } else {
            std::cout << "Unknown option: " << param << "\n";
            ++i;
        }
    }

    // If an input file was given and no action specified, default to compile
    if (!Options.inputFile.empty() &&
        !Options.compileKayte &&
        !Options.runBytecode &&
        !Options.startHttpServer &&
        !Options.startRepl &&
        !Options.compileNative)
    {
        Options.compileKayte = true;
        if (Options.verbose)
            std::cout << "Info: No action specified, defaulting to --compile for input file: "
                      << Options.inputFile << "\n";
    }
}

// ---------------------------------------------------------------------------
// Main Program
// ---------------------------------------------------------------------------
int main(int argc, char* argv[])
{
    // Display banner
    std::cout << "Kayte Language Runtime Environment\n";
    std::cout << "===================================\n\n";

    // No arguments: show help and exit
    if (argc <= 1) {
        showHelp();
        return 0;
    }

    try {
        parseArgs(argc, argv);

        // Debug: Show what was parsed
        if (Options.verbose) {
            std::cout << "Parsed arguments:\n";
            std::cout << "  Input file: "    << Options.inputFile    << "\n";
            std::cout << "  Output file: "   << Options.outputFile   << "\n";
            std::cout << "  Compile native: " << (Options.compileNative  ? "true" : "false") << "\n";
            std::cout << "  Compile bytecode: " << (Options.compileKayte ? "true" : "false") << "\n";
            std::cout << "  Run bytecode: "  << (Options.runBytecode ? "true" : "false") << "\n\n";
        }

        if (Options.showHelp) {
            showHelp();
            return 0;
        }

        if (Options.showVersion) {
            showVersion();
            return 0;
        }

        if (Options.compileNative) {
            compileNativeFile(Options.inputFile, Options.outputFile);
            return 0;
        }

        if (Options.compileKayte) {
            compileKayteFile(Options.inputFile, Options.outputFile);
            return 0;
        }

        if (Options.runBytecode) {
            runBytecodeFile(Options.inputFile);
            return 0;
        }

        if (Options.startHttpServer) {
            startHTTPServer();
            return 0;
        }

        if (Options.startRepl) {
            startREPL();
            return 0;
        }

        // If no specific action, show help
        if (Options.inputFile.empty()) {
            showHelp();
        }

    } catch (const std::bad_alloc&) {
        std::cerr << "FATAL: Access violation / out of memory detected\n";
        std::cerr << "This usually indicates:\n";
        std::cerr << "  1. Null pointer dereference\n";
        std::cerr << "  2. Invalid memory access\n";
        std::cerr << "  3. Array bounds violation\n\n";
        return 2;
    } catch (const std::exception& e) {
        std::cerr << "Error: " << typeid(e).name() << ": " << e.what() << "\n";
        return 1;
    } catch (...) {
        std::cerr << "Error: Unknown exception\n";
        return 1;
    }

    std::cout << "\nProgram execution completed.\n";
    return 0;
}