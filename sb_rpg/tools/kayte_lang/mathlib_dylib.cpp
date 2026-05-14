/*
 * mathlib_dylib.cpp
 * Converted from mathlibdylib.pas (Free Pascal library MathLibDylib) to C++.
 *
 * Thin C-compatible wrappers around TMathLib.
 * Each function maps 1-to-1 to a Pascal "cdecl" export in the original library.
 *
 * Pascal "library" keyword → compile this TU as part of a shared library target.
 * Pascal "exports" section → MATHLIB_BUILDING_DLL must be defined when building
 *                            so that ML_API expands to dllexport / visibility("default").
 *
 * Compile (define MATHLIB_BUILDING_DLL when building, not when consuming):
 *   g++ -std=c++17 -shared -fPIC -DMATHLIB_BUILDING_DLL \
 *       mathlib.cpp mathlib_dylib.cpp -o libmathlib.so
 */

// MATHLIB_BUILDING_DLL must be set by the build system when compiling this file.
#ifndef MATHLIB_BUILDING_DLL
#  define MATHLIB_BUILDING_DLL
#endif

#include "mathlib_dylib.h"
#include "mathlib.h"

// All functions use extern "C" linkage (declared in mathlib_dylib.h).
// Pascal's cdecl calling convention is the default for extern "C" on all
// supported platforms, so no extra annotation is needed here.

// ===========================================================================
// Basic Arithmetic
// ===========================================================================

double  ml_add     (double a, double b)            { return TMathLib::add(a, b);          }
double  ml_subtract(double a, double b)            { return TMathLib::subtract(a, b);     }
double  ml_multiply(double a, double b)            { return TMathLib::multiply(a, b);     }
double  ml_divide  (double a, double b)            { return TMathLib::divide(a, b);       }
double  ml_power   (double base, double exponent)  { return TMathLib::power(base, exponent); }
int32_t ml_modulo  (int32_t a, int32_t b)          { return static_cast<int32_t>(TMathLib::modulo(static_cast<int>(a), static_cast<int>(b))); }

// ===========================================================================
// Trigonometric Functions
// ===========================================================================

double ml_sin   (double angle)          { return TMathLib::sin(angle);         }
double ml_cos   (double angle)          { return TMathLib::cos(angle);         }
double ml_tan   (double angle)          { return TMathLib::tan(angle);         }
double ml_arcsin(double value)          { return TMathLib::arcSin(value);      }
double ml_arccos(double value)          { return TMathLib::arcCos(value);      }
double ml_arctan(double value)          { return TMathLib::arcTan(value);      }
double ml_arctan2(double y, double x)  { return TMathLib::arcTan2(y, x);      }

// ===========================================================================
// Hyperbolic Functions
// ===========================================================================

double ml_sinh(double value) { return TMathLib::sinH(value); }
double ml_cosh(double value) { return TMathLib::cosH(value); }
double ml_tanh(double value) { return TMathLib::tanH(value); }

// ===========================================================================
// Exponential and Logarithmic
// ===========================================================================

double ml_exp  (double value)               { return TMathLib::exp(value);          }
double ml_ln   (double value)               { return TMathLib::ln(value);           }
double ml_log10(double value)               { return TMathLib::log10(value);        }
double ml_log2 (double value)               { return TMathLib::log2(value);         }
double ml_logn (double base, double value)  { return TMathLib::logN(base, value);   }

// ===========================================================================
// Root Functions
// ===========================================================================

double ml_sqrt    (double value)           { return TMathLib::sqrt(value);             }
double ml_cuberoot(double value)           { return TMathLib::cubeRoot(value);         }
double ml_nthroot (double value, int32_t n){ return TMathLib::nthRoot(value, static_cast<int>(n)); }

// ===========================================================================
// Rounding Functions
// ===========================================================================

int64_t ml_round(double value) { return TMathLib::round(value); }
int64_t ml_floor(double value) { return TMathLib::floor(value); }
int64_t ml_ceil (double value) { return TMathLib::ceil(value);  }
int64_t ml_trunc(double value) { return TMathLib::trunc(value); }
double  ml_frac (double value) { return TMathLib::frac(value);  }

// ===========================================================================
// Absolute Value and Sign
// ===========================================================================

double  ml_abs (double value) { return TMathLib::abs(value);                          }
int32_t ml_sign(double value) { return static_cast<int32_t>(TMathLib::sign(value));   }

// ===========================================================================
// Min / Max / Clamp
// ===========================================================================

double ml_min  (double a, double b)                       { return TMathLib::minValue(a, b);          }
double ml_max  (double a, double b)                       { return TMathLib::maxValue(a, b);          }
double ml_clamp(double value, double minval, double maxval){ return TMathLib::clamp(value, minval, maxval); }

// ===========================================================================
// Constants
// ===========================================================================

double ml_pi()          { return TMathLib::pi();          }
double ml_e()           { return TMathLib::e();           }
double ml_goldenratio() { return TMathLib::goldenRatio(); }

// ===========================================================================
// Random
// ===========================================================================

double  ml_random()                        { return TMathLib::random();                }
int32_t ml_random_range(int32_t min, int32_t max) {
    return static_cast<int32_t>(TMathLib::randomRange(static_cast<int>(min),
                                                       static_cast<int>(max)));
}

// ===========================================================================
// Factorial and Combinatorics
// ===========================================================================

int64_t ml_factorial  (int32_t n)           { return TMathLib::factorial(static_cast<int>(n));              }
int64_t ml_permutation(int32_t n, int32_t r){ return TMathLib::permutation(static_cast<int>(n), static_cast<int>(r)); }
int64_t ml_combination(int32_t n, int32_t r){ return TMathLib::combination(static_cast<int>(n), static_cast<int>(r)); }

// ===========================================================================
// Angle Conversion
// ===========================================================================

double ml_degtorad(double degrees) { return TMathLib::degToRad(degrees); }
double ml_radtodeg(double radians) { return TMathLib::radToDeg(radians); }

// ===========================================================================
// Distance and Geometry
// ===========================================================================

double ml_distance2d(double x1, double y1, double x2, double y2)
{
    return TMathLib::distance2D(x1, y1, x2, y2);
}

double ml_distance3d(double x1, double y1, double z1,
                     double x2, double y2, double z2)
{
    return TMathLib::distance3D(x1, y1, z1, x2, y2, z2);
}

bool ml_pointincircle(double px, double py,
                       double cx, double cy, double radius)
{
    return TMathLib::pointInCircle(px, py, cx, cy, radius);
}

// ===========================================================================
// Number Properties
// ===========================================================================

bool    ml_iseven (int32_t n)           { return TMathLib::isEven(static_cast<int>(n));  }
bool    ml_isodd  (int32_t n)           { return TMathLib::isOdd(static_cast<int>(n));   }
bool    ml_isprime(int32_t n)           { return TMathLib::isPrime(static_cast<int>(n)); }
int32_t ml_gcd    (int32_t a, int32_t b){ return static_cast<int32_t>(TMathLib::gcd(static_cast<int>(a), static_cast<int>(b))); }
int32_t ml_lcm    (int32_t a, int32_t b){ return static_cast<int32_t>(TMathLib::lcm(static_cast<int>(a), static_cast<int>(b))); }