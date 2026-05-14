/*
 * mathlib.cpp
 * Converted from mathlib.pas (Free Pascal unit MathLib) to C++.
 *
 * Implements TMathLib — comprehensive math library for Kayte Lang.
 *
 * Pascal → C++ standard library mapping:
 *   Math.Power      → std::pow         (<cmath>)
 *   Math.ArcSin/Cos → std::asin/acos
 *   Math.ArcTan2    → std::atan2
 *   Math.SinH/CosH/TanH → std::sinh/cosh/tanh
 *   Math.Log10/Log2 → std::log10 / std::log2
 *   Math.Floor/Ceil → std::floor / std::ceil  (cast to int64_t)
 *   Math.EnsureRange → std::clamp      (<algorithm>)
 *   Math.Sign        → inline ternary
 *   Math.DegToRad/RadToDeg → multiply by M_PI/180 or 180/M_PI
 *   Math.RoundTo(v, d) → scale by 10^(-d), round, scale back
 *   System.Random   → std::uniform_real/int_distribution (<random>)
 */

#include "mathlib.h"

#include <cmath>
#include <cstdlib>
#include <algorithm>
#include <numeric>
#include <stdexcept>
#include <random>
#include <typeinfo>

// ---------------------------------------------------------------------------
// Internal random engine (replaces Pascal's global Randomize/Random state)
// ---------------------------------------------------------------------------
namespace {
    std::mt19937& rng() {
        static std::mt19937 engine(std::random_device{}());
        return engine;
    }
} // anonymous namespace

// ===========================================================================
// Basic Arithmetic
// ===========================================================================

double TMathLib::add(double a, double b)      { return a + b; }
double TMathLib::subtract(double a, double b) { return a - b; }
double TMathLib::multiply(double a, double b) { return a * b; }

double TMathLib::divide(double a, double b)
{
    if (b == 0.0)
        throw std::invalid_argument("Division by zero");
    return a / b;
}

int TMathLib::modulo(int a, int b)
{
    if (b == 0)
        throw std::invalid_argument("Modulo by zero");
    return a % b;
}

double TMathLib::power(double base, double exponent)
{
    return std::pow(base, exponent);
}

// ===========================================================================
// Trigonometric Functions
// ===========================================================================

double TMathLib::sin   (double angle) { return std::sin(angle);    }
double TMathLib::cos   (double angle) { return std::cos(angle);    }
double TMathLib::tan   (double angle) { return std::tan(angle);    }
double TMathLib::arcSin(double value) { return std::asin(value);   }
double TMathLib::arcCos(double value) { return std::acos(value);   }
double TMathLib::arcTan(double value) { return std::atan(value);   }
double TMathLib::arcTan2(double y, double x) { return std::atan2(y, x); }

// ===========================================================================
// Hyperbolic Functions
// ===========================================================================

double TMathLib::sinH(double value) { return std::sinh(value); }
double TMathLib::cosH(double value) { return std::cosh(value); }
double TMathLib::tanH(double value) { return std::tanh(value); }

// ===========================================================================
// Exponential and Logarithmic Functions
// ===========================================================================

double TMathLib::exp(double value) { return std::exp(value); }

double TMathLib::ln(double value)
{
    if (value <= 0.0)
        throw std::invalid_argument("Logarithm of non-positive value");
    return std::log(value);
}

double TMathLib::log10(double value)
{
    if (value <= 0.0)
        throw std::invalid_argument("Logarithm of non-positive value");
    return std::log10(value);
}

double TMathLib::log2(double value)
{
    if (value <= 0.0)
        throw std::invalid_argument("Logarithm of non-positive value");
    return std::log2(value);
}

// Mirrors Pascal Math.LogN(Base, Value) = ln(Value) / ln(Base)
double TMathLib::logN(double base, double value)
{
    if (value <= 0.0 || base <= 0.0 || base == 1.0)
        throw std::invalid_argument("Invalid logarithm parameters");
    return std::log(value) / std::log(base);
}

// ===========================================================================
// Root Functions
// ===========================================================================

double TMathLib::sqrt(double value)
{
    if (value < 0.0)
        throw std::invalid_argument("Square root of negative number");
    return std::sqrt(value);
}

// Handles negative values by computing -((-value)^(1/3))
// Mirrors Pascal: if Value < 0 then Result := -Power(-Value, 1/3) ...
double TMathLib::cubeRoot(double value)
{
    if (value < 0.0)
        return -std::pow(-value, 1.0 / 3.0);
    return std::pow(value, 1.0 / 3.0);
}

double TMathLib::nthRoot(double value, int n)
{
    if (n == 0)
        throw std::invalid_argument("Cannot compute 0th root");
    if (value < 0.0 && (n % 2 == 0))
        throw std::invalid_argument("Even root of negative number");
    if (value < 0.0)
        return -std::pow(-value, 1.0 / static_cast<double>(n));
    return std::pow(value, 1.0 / static_cast<double>(n));
}

// ===========================================================================
// Rounding Functions
// ===========================================================================

int64_t TMathLib::round(double value)
{
    return static_cast<int64_t>(std::llround(value));
}

// Mirrors Pascal Math.RoundTo(Value, Digits):
//   Digits < 0  → decimal places  (e.g. -2 rounds to 2 d.p.)
//   Digits >= 0 → multiples of 10 (e.g. +2 rounds to nearest 100)
double TMathLib::roundTo(double value, int digits)
{
    const double scale = std::pow(10.0, -static_cast<double>(digits));
    return std::round(value * scale) / scale;
}

int64_t TMathLib::floor(double value)  { return static_cast<int64_t>(std::floor(value)); }
int64_t TMathLib::ceil (double value)  { return static_cast<int64_t>(std::ceil(value));  }
int64_t TMathLib::trunc(double value)  { return static_cast<int64_t>(std::trunc(value)); }

// Returns fractional part: value - trunc(value)
// Mirrors Pascal System.Frac
double TMathLib::frac(double value)
{
    double intPart;
    return std::modf(value, &intPart);
}

// ===========================================================================
// Absolute Value and Sign
// ===========================================================================

double TMathLib::abs(double value) { return std::fabs(value); }

// Returns -1, 0, or +1 — mirrors Pascal Math.Sign
int TMathLib::sign(double value)
{
    if (value > 0.0) return  1;
    if (value < 0.0) return -1;
    return 0;
}

// ===========================================================================
// Min / Max / Clamp
// ===========================================================================

double TMathLib::minValue(double a, double b) { return std::fmin(a, b); }
double TMathLib::maxValue(double a, double b) { return std::fmax(a, b); }

// Mirrors Pascal Math.EnsureRange → std::clamp (C++17)
double TMathLib::clamp(double value, double minVal, double maxVal)
{
    return std::clamp(value, minVal, maxVal);
}

// ===========================================================================
// Mathematical Constants
// ===========================================================================

double TMathLib::pi()          { return M_PI; }
double TMathLib::e()           { return std::exp(1.0); }   // mirrors Pascal System.Exp(1)
double TMathLib::goldenRatio() { return (1.0 + TMathLib::sqrt(5.0)) / 2.0; }

// ===========================================================================
// Statistical Functions
// ===========================================================================

double TMathLib::sum(const std::vector<double>& values)
{
    double total = 0.0;
    for (double v : values)
        total += v;
    return total;
}

double TMathLib::average(const std::vector<double>& values)
{
    if (values.empty())
        throw std::invalid_argument("Cannot compute average of empty array");
    return sum(values) / static_cast<double>(values.size());
}

double TMathLib::variance(const std::vector<double>& values)
{
    if (values.size() < 2)
        throw std::invalid_argument("Need at least 2 values for variance");
    const double avg = average(values);
    double sumSq = 0.0;
    for (double v : values)
        sumSq += std::pow(v - avg, 2.0);
    return sumSq / static_cast<double>(values.size() - 1);  // sample variance
}

double TMathLib::stdDev(const std::vector<double>& values)
{
    return TMathLib::sqrt(variance(values));
}

// Mirrors Pascal bubble-sort based Median implementation
double TMathLib::median(const std::vector<double>& values)
{
    if (values.empty())
        throw std::invalid_argument("Cannot compute median of empty array");

    std::vector<double> sorted = values;  // copy — matches Pascal SortedValues
    std::sort(sorted.begin(), sorted.end());

    const size_t len = sorted.size();
    if (len % 2 == 1)
        return sorted[len / 2];
    else
        return (sorted[len / 2 - 1] + sorted[len / 2]) / 2.0;
}

// ===========================================================================
// Random Number Functions
// ===========================================================================

// Returns a double in [0.0, 1.0) — mirrors Pascal System.Random (no args)
double TMathLib::random()
{
    std::uniform_real_distribution<double> dist(0.0, 1.0);
    return dist(rng());
}

// Returns an int in [0, range) — mirrors Pascal System.Random(Range)
int TMathLib::random(int range)
{
    if (range <= 0)
        throw std::invalid_argument("Range must be positive");
    std::uniform_int_distribution<int> dist(0, range - 1);
    return dist(rng());
}

// Returns an int in [min, max] — mirrors Pascal RandomRange(Min, Max+1)
// Note: Pascal's implementation was Min + Random(Max - Min + 1)
int TMathLib::randomRange(int min, int max)
{
    if (min >= max)
        throw std::invalid_argument("Min must be less than Max");
    std::uniform_int_distribution<int> dist(min, max);
    return dist(rng());
}

// ===========================================================================
// Factorial and Combinatorics
// ===========================================================================

int64_t TMathLib::factorial(int n)
{
    if (n < 0)
        throw std::invalid_argument("Factorial of negative number");
    if (n > 20)
        throw std::overflow_error("Factorial overflow (use N <= 20)");
    int64_t result = 1;
    for (int i = 2; i <= n; ++i)
        result *= static_cast<int64_t>(i);
    return result;
}

int64_t TMathLib::permutation(int n, int r)
{
    if (n < 0 || r < 0 || r > n)
        throw std::invalid_argument("Invalid permutation parameters");
    int64_t result = 1;
    for (int i = n - r + 1; i <= n; ++i)
        result *= static_cast<int64_t>(i);
    return result;
}

int64_t TMathLib::combination(int n, int r)
{
    if (n < 0 || r < 0 || r > n)
        throw std::invalid_argument("Invalid combination parameters");
    // Use the symmetry C(n,r) = C(n, n-r) to minimise multiplications
    if (r > n - r)
        return permutation(n, r) / factorial(r);
    else
        return permutation(n, n - r) / factorial(n - r);
}

// ===========================================================================
// Angle Conversion
// ===========================================================================

// Mirrors Pascal Math.DegToRad
double TMathLib::degToRad(double degrees)
{
    return degrees * (M_PI / 180.0);
}

// Mirrors Pascal Math.RadToDeg
double TMathLib::radToDeg(double radians)
{
    return radians * (180.0 / M_PI);
}

// ===========================================================================
// Distance and Geometry
// ===========================================================================

double TMathLib::distance2D(double x1, double y1, double x2, double y2)
{
    return TMathLib::sqrt(std::pow(x2 - x1, 2.0) + std::pow(y2 - y1, 2.0));
}

double TMathLib::distance3D(double x1, double y1, double z1,
                             double x2, double y2, double z2)
{
    return TMathLib::sqrt(std::pow(x2 - x1, 2.0) +
                          std::pow(y2 - y1, 2.0) +
                          std::pow(z2 - z1, 2.0));
}

bool TMathLib::pointInCircle(double px, double py,
                              double cx, double cy, double radius)
{
    return distance2D(px, py, cx, cy) <= radius;
}

// ===========================================================================
// Number Properties
// ===========================================================================

bool TMathLib::isEven(int n) { return (n % 2) == 0; }
bool TMathLib::isOdd (int n) { return (n % 2) != 0; }

bool TMathLib::isPrime(int n)
{
    if (n <= 1) return false;
    if (n <= 3) return true;
    if (n % 2 == 0 || n % 3 == 0) return false;
    for (int i = 5; static_cast<long long>(i) * i <= n; i += 6)
        if (n % i == 0 || n % (i + 2) == 0)
            return false;
    return true;
}

// Euclidean GCD — mirrors Pascal iterative implementation
int TMathLib::gcd(int a, int b)
{
    a = std::abs(a);
    b = std::abs(b);
    while (b != 0) {
        int temp = b;
        b = a % b;
        a = temp;
    }
    return a;
}

int TMathLib::lcm(int a, int b)
{
    if (a == 0 || b == 0) return 0;
    return std::abs(a * b) / gcd(a, b);
}