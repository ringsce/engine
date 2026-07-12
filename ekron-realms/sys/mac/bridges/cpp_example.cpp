// C++ example bridge - see bridges.md. Demonstrates wrapping real C++ (a
// class, std::string) behind a flat extern "C" ABI, the same pattern
// sys/mac/qt6launcher.cpp uses for the real Qt6 picker, but without the Qt
// dependency so this is a minimal, copy-pasteable starting point.
#include <string>
#include <cstring>
#include <cstdlib>

class Greeter {
public:
    explicit Greeter(const std::string &name) : name_(name) {}
    std::string greeting() const { return "Hello, " + name_ + " (from C++)"; }
private:
    std::string name_;
};

extern "C" {

// Returns a heap-allocated C string the caller must free with
// cpp_bridge_free_string() - ownership crosses the language boundary here,
// so it's made explicit with a matching free function rather than assuming
// the caller's allocator matches this library's (Pascal's FreeMem won't).
char *cpp_bridge_greet(const char *name) {
    Greeter g(name ? name : "stranger");
    std::string result = g.greeting();
    char *buf = static_cast<char *>(malloc(result.size() + 1));
    if (buf) {
        std::memcpy(buf, result.c_str(), result.size() + 1);
    }
    return buf;
}

void cpp_bridge_free_string(char *s) {
    free(s);
}

} // extern "C"
