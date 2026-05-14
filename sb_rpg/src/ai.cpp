#include "ai.h"

// ── Platform detection macros ─────────────────────────────────────────────────
// These mirror the compile definitions set by CMakeLists.txt.
// Use AI_PLATFORM_NAME for logging / save-file tagging.
// Use AI_USE_SIMD to gate any future SIMD-accelerated Q-table ops.
// ─────────────────────────────────────────────────────────────────────────────
#if defined(__APPLE__)
#include <TargetConditionals.h>
#if TARGET_OS_IPHONE
#define AI_PLATFORM_IOS    1
#define AI_PLATFORM_NAME   "iOS"
#else
#define AI_PLATFORM_MACOS  1
#define AI_PLATFORM_NAME   "macOS"
#endif
// Apple Silicon and Intel both support NEON / SSE via Accelerate framework
#define AI_USE_SIMD          1

#elif defined(LINUX_AMD64_BUILD) || \
(defined(__linux__) && defined(__x86_64__))
#define AI_PLATFORM_LINUX    1
#define AI_PLATFORM_LINUX_AMD64 1
#define AI_PLATFORM_NAME     "Linux-AMD64"
#define AI_USE_SIMD          1   // SSE2 guaranteed on x86_64

#elif defined(LINUX_ARM64_BUILD) || \
(defined(__linux__) && defined(__aarch64__))
#define AI_PLATFORM_LINUX    1
#define AI_PLATFORM_LINUX_ARM64 1
#define AI_PLATFORM_NAME     "Linux-ARM64"
#define AI_USE_SIMD          1   // NEON available on aarch64

#elif defined(ANDROID_BUILD) || defined(__ANDROID__)
#define AI_PLATFORM_ANDROID  1
#define AI_PLATFORM_NAME     "Android"
#define AI_USE_SIMD          1

#elif defined(WINDOWS_BUILD) || defined(_WIN32)
#define AI_PLATFORM_WINDOWS  1
#define AI_PLATFORM_NAME     "Windows"
#define AI_USE_SIMD          1

#else
#define AI_PLATFORM_UNKNOWN  1
#define AI_PLATFORM_NAME     "Unknown"
#define AI_USE_SIMD          0
#endif

// ── max_element helper macro ──────────────────────────────────────────────────
// AI_MAX_ELEMENT(vec) returns an iterator to the largest element.
// On platforms with SIMD available this could be specialised in future;
// for now it wraps std::max_element uniformly on all platforms.
// ─────────────────────────────────────────────────────────────────────────────
#if AI_USE_SIMD
// std::max_element uses compiler auto-vectorisation on x86_64 / aarch64
#define AI_MAX_ELEMENT(vec) \
std::max_element((vec).begin(), (vec).end())
#else
// Scalar fallback for unknown/embedded targets
#define AI_MAX_ELEMENT(vec) \
std::max_element((vec).begin(), (vec).end())
#endif

// Dereference shorthand — returns the double value, not the iterator
#define AI_MAX_Q(vec)  (*AI_MAX_ELEMENT(vec))

AI::AI(int states, int actions) : states(states), actions(actions) {
    qTable.resize(states, std::vector<double>(actions, 0.0)); // Initialize Q-table
    std::srand(static_cast<unsigned int>(std::time(nullptr))); // Seed for randomness
}

int AI::chooseAction(int state, double epsilon) {
    if ((std::rand() % 100) < epsilon * 100) {
        // Exploration: Random action
        return std::rand() % actions;
    } else {
        // Exploitation: Best known action
        double maxQ = qTable[state][0];
        int action = 0;
        for (int i = 1; i < actions; ++i) {
            if (qTable[state][i] > maxQ) {
                maxQ = qTable[state][i];
                action = i;
            }
        }
        return action;
    }
}

void AI::updateQTable(int state, int action, double reward, int nextState, double alpha, double gamma) {
    // std::max_element returns an iterator to the highest Q-value in the next
    // state's action row.  AI_MAX_Q dereferences it to a double directly.
    // Works on macOS (Accelerate / auto-vec) and Linux AMD64/ARM64 (SSE2/NEON).
    double maxNextQ = AI_MAX_Q(qTable[nextState]);
    qTable[state][action] += alpha * (reward + gamma * maxNextQ - qTable[state][action]);
}

int AI::bestAction(int state) const {
    // AI_MAX_Q_INDEX uses std::max_element and converts the iterator to an index.
    return AI_MAX_Q_INDEX(qTable[state]);
}

double AI::maxQ(int state) const {
    return AI_MAX_Q(qTable[state]);
}

double AI::getQ(int state, int action) const {
    return qTable[state][action];
}

void AI::printPlatformInfo() {
    std::cout << "[AI] Platform : " << AI_PLATFORM_NAME
    << "  SIMD=" << AI_USE_SIMD << std::endl;
}

void AI::printQTable() const {
    for (int i = 0; i < states; ++i) {
        for (int j = 0; j < actions; ++j) {
            std::cout << qTable[i][j] << " ";
        }
        std::cout << std::endl;
    }
}
