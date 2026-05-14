/*
 * cli.cpp
 * Converted from cli.pas (Free Pascal / Lazarus unit CLI) to C++.
 *
 * Implements:
 *   TBytecodeGenerator  — binary serialisation of TByteCodeProgram
 *   TCLIHandler         — argument parsing and action dispatch
 *   initializeCLIHandler() — top-level entry point (mirrors Pascal procedure)
 */

#include "cli.h"

#include <iostream>
#include <fstream>
#include <stdexcept>
#include <filesystem>
#include <algorithm>
#include <typeinfo>

#ifdef _WIN32
  #include <windows.h>
  #define PLATFORM_SLEEP(ms) Sleep(ms)
#else
  #include <unistd.h>
  #define PLATFORM_SLEEP(ms) usleep((ms) * 1000)
#endif

namespace fs = std::filesystem;

// ---------------------------------------------------------------------------
// Internal helpers
// ---------------------------------------------------------------------------

// Pascal ChangeFileExt(path, ext) — ext must start with '.' or be ""
static std::string changeFileExt(const std::string& path, const std::string& newExt)
{
    fs::path p(path);
    if (newExt.empty())
        return (p.parent_path() / p.stem()).string();
    return (p.parent_path() / (p.stem().string() + newExt)).string();
}

// ---------------------------------------------------------------------------
// TBytecodeGenerator — LoadProgramFromFile
// Mirrors: function TBytecodeGenerator.LoadProgramFromFile(...)
// ---------------------------------------------------------------------------
TByteCodeProgram* TBytecodeGenerator::loadProgramFromFile(const std::string& inputFilePath)
{
    TByteCodeProgram* result = new TByteCodeProgram();

    std::ifstream file(inputFilePath, std::ios::binary);
    if (!file.is_open())
        throw std::runtime_error("Cannot open file for reading: " + inputFilePath);

    // Typed helpers that read directly from the stream
    auto readInt32 = [&]() -> int32_t {
        int32_t v = 0;
        file.read(reinterpret_cast<char*>(&v), sizeof(v));
        return v;
    };

    auto readRawString = [&](int32_t len) -> std::string {
        std::string s(static_cast<size_t>(len), '\0');
        if (len > 0)
            file.read(&s[0], len);
        return s;
    };

    // 1. Read ProgramTitle
    {
        int32_t len = readInt32();
        result->programTitle = readRawString(len);
    }

    // 2. Read Instructions
    {
        int32_t len = readInt32();
        result->instructions.resize(static_cast<size_t>(len));
        if (len > 0)
            file.read(reinterpret_cast<char*>(result->instructions.data()),
                      len * static_cast<int32_t>(sizeof(TBCInstruction)));
    }

    // 3. Read StringLiterals
    {
        int32_t len = readInt32();
        for (int32_t i = 0; i < len; ++i) {
            int32_t keyLen = readInt32();
            result->stringLiterals.push_back(readRawString(keyLen));
        }
    }

    // 4. Read IntegerLiterals
    {
        int32_t len = readInt32();
        result->integerLiterals.resize(static_cast<size_t>(len));
        if (len > 0)
            file.read(reinterpret_cast<char*>(result->integerLiterals.data()),
                      len * static_cast<int32_t>(sizeof(int64_t)));
    }

    // 5. Read VariableMap
    {
        int32_t len = readInt32();
        for (int32_t i = 0; i < len; ++i) {
            int32_t keyLen = readInt32();
            std::string key = readRawString(keyLen);
            int32_t value   = readInt32();
            result->variableMap[key] = value;
        }
    }

    // 6. Read SubroutineMap
    {
        int32_t len = readInt32();
        for (int32_t i = 0; i < len; ++i) {
            int32_t keyLen = readInt32();
            std::string key = readRawString(keyLen);
            int32_t value   = readInt32();
            result->subroutineMap[key] = value;
        }
    }

    // 7. Read FormMap
    {
        int32_t len = readInt32();
        for (int32_t i = 0; i < len; ++i) {
            int32_t keyLen = readInt32();
            std::string key = readRawString(keyLen);
            int32_t value   = readInt32();
            result->formMap[key] = value;
        }
    }

    return result;
}

// ---------------------------------------------------------------------------
// TBytecodeGenerator — SaveProgramToFile
// Mirrors: procedure TBytecodeGenerator.SaveProgramToFile(...)
// ---------------------------------------------------------------------------
void TBytecodeGenerator::saveProgramToFile(TByteCodeProgram* program,
                                            const std::string& outputFilePath)
{
    std::ofstream file(outputFilePath, std::ios::binary | std::ios::trunc);
    if (!file.is_open())
        throw std::runtime_error("Cannot open file for writing: " + outputFilePath);

    auto writeInt32 = [&](int32_t v) {
        file.write(reinterpret_cast<const char*>(&v), sizeof(v));
    };

    auto writeRawString = [&](const std::string& s) {
        int32_t len = static_cast<int32_t>(s.size());
        writeInt32(len);
        if (len > 0)
            file.write(s.data(), len);
    };

    // 1. Write ProgramTitle
    writeRawString(program->programTitle);

    // 2. Write Instructions
    {
        int32_t len = static_cast<int32_t>(program->instructions.size());
        writeInt32(len);
        if (len > 0)
            file.write(reinterpret_cast<const char*>(program->instructions.data()),
                       len * static_cast<int32_t>(sizeof(TBCInstruction)));
    }

    // 3. Write StringLiterals
    {
        writeInt32(static_cast<int32_t>(program->stringLiterals.size()));
        for (const auto& s : program->stringLiterals)
            writeRawString(s);
    }

    // 4. Write IntegerLiterals
    {
        int32_t len = static_cast<int32_t>(program->integerLiterals.size());
        writeInt32(len);
        if (len > 0)
            file.write(reinterpret_cast<const char*>(program->integerLiterals.data()),
                       len * static_cast<int32_t>(sizeof(int64_t)));
    }

    // 5. Write VariableMap
    {
        writeInt32(static_cast<int32_t>(program->variableMap.size()));
        for (const auto& [key, value] : program->variableMap) {
            writeRawString(key);
            writeInt32(value);
        }
    }

    // 6. Write SubroutineMap
    {
        writeInt32(static_cast<int32_t>(program->subroutineMap.size()));
        for (const auto& [key, value] : program->subroutineMap) {
            writeRawString(key);
            writeInt32(value);
        }
    }

    // 7. Write FormMap
    {
        writeInt32(static_cast<int32_t>(program->formMap.size()));
        for (const auto& [key, value] : program->formMap) {
            writeRawString(key);
            writeInt32(value);
        }
    }
}

// ===========================================================================
// TCLIHandler
// ===========================================================================

// ---------------------------------------------------------------------------
// Constructor / Destructor
// Mirrors: constructor TCLIHandler.Create / destructor TCLIHandler.Destroy
// ---------------------------------------------------------------------------
TCLIHandler::TCLIHandler(const std::string& appName,
                          const std::string& appVersion)
    : m_appName(appName)
    , m_appVersion(appVersion)
{
    // m_options members are zero-/empty-initialised by TCLIOptions defaults
}

TCLIHandler::~TCLIHandler() = default;

// ---------------------------------------------------------------------------
// showHelp
// Mirrors: procedure TCLIHandler.ShowHelp
// ---------------------------------------------------------------------------
void TCLIHandler::showHelp()
{
    std::cout << "Usage: " << m_appName << " [OPTIONS] [FILE]\n"
              << "\n"
              << "Options:\n"
              << "  --help           Show this help message and exit\n"
              << "  -v, --version    Show the version information and exit\n"
              << "  --verbose        Run in verbose mode\n"
              << "  --compile <file> Compile a .kayte source file to bytecode\n"
              << "  --run <file>     Run a bytecode (.bytecode) file\n"
              << "  -o <file>        Specify the output bytecode file when compiling\n"
              << "  --http           Starts a simple HTTP server\n"
              << "\n"
              << "If no --compile or --run option is given, FILE is assumed to be a Kayte source file to compile.\n"
              << "Default output file for compilation is <input_file_name>.bytecode\n"
              << "\n";
}

// ---------------------------------------------------------------------------
// showVersion
// Mirrors: procedure TCLIHandler.ShowVersion
// ---------------------------------------------------------------------------
void TCLIHandler::showVersion()
{
    std::cout << m_appName << " version " << m_appVersion << "\n";
}

// ---------------------------------------------------------------------------
// startHTTPServer
// Mirrors: procedure TCLIHandler.StartHTTPServer
// ---------------------------------------------------------------------------
void TCLIHandler::startHTTPServer()
{
    const int port = 9090;
    bool stopSignal = false;

    std::cout << "Starting Kings server on port " << port << "...\n";

    TSimpleHTTPServer* server = nullptr;
    try {
        server = new TSimpleHTTPServer(port);
        try {
            server->startServer();
            std::cout << "Server is running. Press [Ctrl+C] to stop...\n";

            // Keep the main thread alive (mirrors Pascal while not StopSignal do Sleep)
            while (!stopSignal)
                PLATFORM_SLEEP(1000);

        } catch (const std::exception& e) {
            std::cout << "An error occurred while starting the server: "
                      << e.what() << "\n";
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
// compileKayteFile
// Mirrors: procedure TCLIHandler.CompileKayteFile(...)
// ---------------------------------------------------------------------------
void TCLIHandler::compileKayteFile(const std::string& inputFile,
                                    const std::string& outputFile)
{
    if (!fs::exists(inputFile)) {
        std::cout << "Error: Input file not found: " << inputFile << "\n";
        return;
    }

    if (m_options.verbose)
        std::cout << "Compiling " << inputFile << "...\n";

    // Load source lines (mirrors TStringList.LoadFromFile)
    std::vector<std::string> sourceLines;
    {
        std::ifstream ifs(inputFile);
        if (!ifs.is_open())
            throw std::runtime_error("Cannot open source file: " + inputFile);
        std::string line;
        while (std::getline(ifs, line))
            sourceLines.push_back(line);
    }

    if (m_options.verbose) std::cout << "Creating lexer...\n";

    // Pass sourceLines directly — mirrors TLexer.Create(SourceCode: TStringList)
    TLexer* lexer = new TLexer(sourceLines);
    try {
        if (m_options.verbose) std::cout << "Creating parser...\n";

        TParser* parser = new TParser(lexer);
        try {
            if (m_options.verbose) std::cout << "Parsing source code...\n";

            TByteCodeProgram* bytecodeProgram = parser->parse();

            // Determine output path
            std::string outputFilePath =
                outputFile.empty() ? changeFileExt(inputFile, ".bytecode") : outputFile;

            if (m_options.verbose)
                std::cout << "Saving bytecode to " << outputFilePath << "...\n";

            TBytecodeGenerator generator;
            generator.saveProgramToFile(bytecodeProgram, outputFilePath);
            std::cout << "Compilation successful! Bytecode saved to "
                      << outputFilePath << "\n";

            delete bytecodeProgram;

        } catch (...) {
            delete parser;
            delete lexer;
            throw;
        }
        delete parser;

    } catch (...) {
        delete lexer;
        throw;
    }
    delete lexer;
}

// ---------------------------------------------------------------------------
// runBytecodeFile
// Mirrors: procedure TCLIHandler.RunBytecodeFile(...)
// ---------------------------------------------------------------------------
void TCLIHandler::runBytecodeFile(const std::string& bytecodeFile)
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
// parseArgs
// Mirrors: procedure TCLIHandler.ParseArgs
// ---------------------------------------------------------------------------
void TCLIHandler::parseArgs(int argc, char* argv[])
{
    bool isPositionalFile = false;
    m_options.outputFile      = "";
    m_options.startHttpServer = false;

    // argv[0] is the program name; arguments start at index 1
    int i = 1;
    while (i < argc) {
        std::string param = argv[i];

        if (param == "--help") {
            m_options.showHelp = true;

        } else if (param == "-v" || param == "--version") {
            m_options.showVersion = true;

        } else if (param == "--verbose") {
            m_options.verbose = true;

        } else if (param == "--compile") {
            m_options.compileKayte = true;
            ++i;
            if (i < argc)
                m_options.inputFile = argv[i];
            else
                std::cout << "Error: Missing file path for --compile option\n";

        } else if (param == "--run") {
            m_options.runBytecode = true;
            ++i;
            if (i < argc)
                m_options.inputFile = argv[i];
            else
                std::cout << "Error: Missing file path for --run option\n";

        } else if (param == "--http") {
            m_options.startHttpServer = true;

        } else if (param == "-o") {
            ++i;
            if (i < argc)
                m_options.outputFile = argv[i];
            else
                std::cout << "Error: Missing file path for -o option\n";

        } else if ((i == argc - 1) && !isPositionalFile) {
            // Last positional argument with no flag — treat as input file
            // (mirrors Pascal: if (I = ParamCount) and (not IsPositionalFile))
            m_options.inputFile = param;
            isPositionalFile    = true;

        } else {
            std::cout << "Unknown option or unexpected argument: " << param << "\n";
        }

        ++i;
    }

    // If a positional file was given and no explicit action, default to compile
    if (isPositionalFile &&
        !m_options.compileKayte &&
        !m_options.runBytecode  &&
        !m_options.startHttpServer)
    {
        m_options.compileKayte = true;
        if (m_options.verbose)
            std::cout << "Info: No action specified, defaulting to --compile for input file: "
                      << m_options.inputFile << "\n";
    }
}

// ---------------------------------------------------------------------------
// execute
// Mirrors: procedure TCLIHandler.Execute
// ---------------------------------------------------------------------------
void TCLIHandler::execute()
{
    if (m_options.showHelp) {
        showHelp();
        return;
    }

    if (m_options.showVersion) {
        showVersion();
        return;
    }

    if (m_options.compileKayte) {
        compileKayteFile(m_options.inputFile, m_options.outputFile);
        return;
    }

    if (m_options.runBytecode) {
        runBytecodeFile(m_options.inputFile);
        return;
    }

    if (m_options.startHttpServer) {
        startHTTPServer();
        return;
    }

    // Fallback: if nothing was selected (no file, no flag) show help
    if (!m_options.showHelp    &&
        !m_options.showVersion &&
        !m_options.compileKayte &&
        !m_options.runBytecode  &&
        m_options.inputFile.empty())
    {
        showHelp();
    }
}

// ===========================================================================
// initializeCLIHandler  (mirrors Pascal procedure InitializeCLIHandler)
// ===========================================================================
void initializeCLIHandler(int argc, char* argv[])
{
    TCLIHandler* handler = new TCLIHandler("kaytecc", "0.9.0");
    try {
        try {
            if (argc > 1) {
                handler->parseArgs(argc, argv);
                handler->execute();
            } else {
                handler->showHelp();
            }
        } catch (const std::exception& e) {
            std::cout << "Error while handling CLI: " << e.what() << "\n";
            std::cout << "Usage: kc [options]\n";
            std::cout << "Try \"kc --help\" for more information.\n";
        }
    } catch (...) {}

    delete handler;
}