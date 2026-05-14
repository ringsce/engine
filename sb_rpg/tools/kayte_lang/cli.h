#pragma once

/*
 * cli.h
 * Converted from cli.pas (Free Pascal / Lazarus unit CLI) to C++.
 *
 * Mirrors the Pascal unit's interface section:
 *   - TBytecodeGenerator  (load / save bytecode files)
 *   - TCLIOptions         (command-line option record)
 *   - TCLIHandler         (parses args and dispatches actions)
 *   - initializeCLIHandler() free function
 */

#include <string>
#include <vector>
#include <map>
#include <cstdint>

// ---------------------------------------------------------------------------
// Forward declarations for project headers
// (mirrors the Pascal "uses" clause in cli.pas)
// ---------------------------------------------------------------------------
#include "BytecodeTypes.h"
#include "TokenDefs.h"
#include "Lexer.h"
#include "Parser.h"
#include "SimpleHTTPServer.h"
#include "VirtualMachine.h"

// ---------------------------------------------------------------------------
// TBytecodeGenerator
// Handles serialisation / deserialisation of TByteCodeProgram to/from disk.
// ---------------------------------------------------------------------------
class TBytecodeGenerator {
public:
    void              saveProgramToFile(TByteCodeProgram* program,
                                        const std::string& outputFilePath);
    TByteCodeProgram* loadProgramFromFile(const std::string& inputFilePath);
};

// ---------------------------------------------------------------------------
// TCLIOptions  (Pascal record → C++ struct with sensible defaults)
// ---------------------------------------------------------------------------
struct TCLIOptions {
    bool        showHelp        = false;
    bool        showVersion     = false;
    bool        verbose         = false;
    bool        compileKayte   = false;
    bool        runBytecode     = false;
    std::string inputFile;
    std::string outputFile;
    bool        startHttpServer = false;
};

// ---------------------------------------------------------------------------
// TCLIHandler
// Owns an options struct, parses argv, and dispatches to the right action.
// ---------------------------------------------------------------------------
class TCLIHandler {
public:
    explicit TCLIHandler(const std::string& appName,
                         const std::string& appVersion);
    ~TCLIHandler();

    // Public interface (mirrors Pascal's public section)
    void parseArgs(int argc, char* argv[]);
    void execute();

    // Exposed so InitializeCLIHandler can call showHelp when argc == 1
    void showHelp();

private:
    TCLIOptions m_options;
    std::string m_appName;
    std::string m_appVersion;

    void showVersion();
    void compileKayteFile(const std::string& inputFile,
                           const std::string& outputFile);
    void runBytecodeFile(const std::string& bytecodeFile);
    void startHTTPServer();
};

// ---------------------------------------------------------------------------
// Free function — mirrors Pascal's InitializeCLIHandler procedure
// ---------------------------------------------------------------------------
void initializeCLIHandler(int argc, char* argv[]);