#ifndef AI_H
#define AI_H

// ── C++ standard headers ──────────────────────────────────────────────────────
#include <vector>
#include <algorithm>   // std::max_element
#include <cstdlib>     // std::rand, std::srand
#include <ctime>       // std::time
#include <iostream>    // std::cout
#include <string>      // AI_PLATFORM_NAME usage

// =============================================================================
//  Platform detection macros
//  Mirrors the compile definitions set by CMakeLists.txt so every translation
//  unit that includes ai.h gets the same platform tags without needing -D flags.
// =============================================================================
#if defined(__APPLE__)
#include <TargetConditionals.h>
#if TARGET_OS_IPHONE
#define AI_PLATFORM_IOS           1
#define AI_PLATFORM_NAME          "iOS"
#else
#define AI_PLATFORM_MACOS         1
#define AI_PLATFORM_NAME          "macOS"
#endif
#define AI_USE_SIMD                 1   // Accelerate / auto-vec on Apple Silicon + Intel

#elif defined(LINUX_AMD64_BUILD) || \
(defined(__linux__) && defined(__x86_64__))
#define AI_PLATFORM_LINUX           1
#define AI_PLATFORM_LINUX_AMD64     1
#define AI_PLATFORM_NAME            "Linux-AMD64"
#define AI_USE_SIMD                 1   // SSE2 guaranteed on x86_64

#elif defined(LINUX_ARM64_BUILD) || \
(defined(__linux__) && defined(__aarch64__))
#define AI_PLATFORM_LINUX           1
#define AI_PLATFORM_LINUX_ARM64     1
#define AI_PLATFORM_NAME            "Linux-ARM64"
#define AI_USE_SIMD                 1   // NEON on aarch64

#elif defined(ANDROID_BUILD) || defined(__ANDROID__)
#define AI_PLATFORM_ANDROID         1
#define AI_PLATFORM_NAME            "Android"
#define AI_USE_SIMD                 1

#elif defined(WINDOWS_BUILD) || defined(_WIN32)
#define AI_PLATFORM_WINDOWS         1
#define AI_PLATFORM_NAME            "Windows"
#define AI_USE_SIMD                 1

#else
#define AI_PLATFORM_UNKNOWN         1
#define AI_PLATFORM_NAME            "Unknown"
#define AI_USE_SIMD                 0
#endif

// =============================================================================
//  Q-table helper macros
//
//  AI_MAX_ELEMENT(vec)   iterator to the maximum element in a std::vector<double>
//  AI_MAX_Q(vec)         double value of the maximum element
//  AI_MAX_Q_INDEX(vec)   int index  of the maximum element  (argmax)
//
//  All resolve to std::max_element.  The compiler auto-vectorises this on
//  x86_64 (SSE/AVX) and aarch64 (NEON) when optimisation is enabled.
// =============================================================================
#define AI_MAX_ELEMENT(vec) \
std::max_element((vec).begin(), (vec).end())

#define AI_MAX_Q(vec) \
(*AI_MAX_ELEMENT(vec))

#define AI_MAX_Q_INDEX(vec) \
(static_cast<int>(AI_MAX_ELEMENT(vec) - (vec).begin()))

// =============================================================================
//  class AI  —  tabular Q-learning agent
//
//  Implements the standard Q-learning update rule:
//    Q(s,a) ← Q(s,a) + α · [ r + γ · max_a' Q(s',a') − Q(s,a) ]
//
//  Parameters
//  ----------
//  states   : number of discrete environment states
//  actions  : number of discrete actions per state
//  alpha    : learning rate       (0 < α ≤ 1)
//  gamma    : discount factor     (0 ≤ γ ≤ 1)
//  epsilon  : exploration rate for ε-greedy selection (0 ≤ ε ≤ 1)
// =============================================================================
class AI {
public:
    // ── Construction / destruction ────────────────────────────────────────────
    // Initialises a zero-filled Q-table of size (states × actions) and seeds
    // the PRNG with the current wall-clock time.
    AI(int states, int actions);

    // Default destructor — qTable is RAII, nothing to free manually.
    ~AI() = default;

    // Non-copyable, movable
    AI(const AI&)            = delete;
    AI& operator=(const AI&) = delete;
    AI(AI&&)                 = default;
    AI& operator=(AI&&)      = default;

    // ── Action selection ──────────────────────────────────────────────────────
    // ε-greedy: with probability epsilon explore (random), else exploit (argmax).
    int chooseAction(int state, double epsilon);

    // Greedy policy — equivalent to chooseAction(state, 0.0).
    // Uses AI_MAX_Q_INDEX macro so the compiler can vectorise the argmax scan.
    int bestAction(int state) const;

    // ── Q-table update ────────────────────────────────────────────────────────
    // Single-step Q-learning update for transition (state, action, reward, nextState).
    //   alpha : learning rate
    //   gamma : discount factor
    // Uses AI_MAX_Q macro to find max_a' Q(s',a') via std::max_element.
    void updateQTable(int state, int action, double reward,
                      int nextState, double alpha, double gamma);

    // ── Q-value accessors ─────────────────────────────────────────────────────
    // Returns the highest Q-value across all actions in state s.
    double maxQ(int state) const;

    // Direct read access to a single Q-value.
    double getQ(int state, int action) const;

    // ── Diagnostics ───────────────────────────────────────────────────────────
    // Prints the full Q-table to stdout (space-separated, one row per state).
    void printQTable() const;

    // Prints the compile-time AI_PLATFORM_NAME string.
    static void printPlatformInfo();

    // ── Size accessors ────────────────────────────────────────────────────────
    int numStates()  const { return states;  }
    int numActions() const { return actions; }

private:
    int states;   // number of environment states
    int actions;  // number of actions per state

    // Q-table: qTable[state][action] = estimated cumulative future reward
    std::vector<std::vector<double>> qTable;
};

#endif // AI_H
