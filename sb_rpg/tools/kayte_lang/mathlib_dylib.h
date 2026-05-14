#pragma once

/*
 * mathlib_dylib.h
 * Converted from mathlibdylib.pas (Free Pascal library MathLibDylib) to C++.
 *
 * C-compatible header for the MathLib shared library (.dll / .so / .dylib).
 * Include this in any project (C or C++) that loads the library.
 *
 * Pascal "exports" section → extern "C" + visibility attributes below.
 *
 * Build as a shared library:
 *   g++ -std=c++17 -shared -fPIC -O2 \
 *       mathlib.cpp mathlib_dylib.cpp \
 *       -o libmathlib.so          (Linux)
 *   clang++ -std=c++17 -shared -fPIC -O2 \
 *       mathlib.cpp mathlib_dylib.cpp \
 *       -o libmathlib.dylib       (macOS)
 *   cl /std:c++17 /LD mathlib.cpp mathlib_dylib.cpp \
 *       /Fe:mathlib.dll           (MSVC / Windows)
 */

#include <cstdint>
#include <stdbool.h>

// ---------------------------------------------------------------------------
// Export / import macro (mirrors Pascal cdecl + exports behaviour)
//   When building the library  → ML_API = export
//   When consuming the library → ML_API = import (Windows) or nothing (ELF)
// ---------------------------------------------------------------------------
#if defined(_WIN32) || defined(_WIN64)
  #ifdef MATHLIB_BUILDING_DLL
    #define ML_API __declspec(dllexport)
  #else
    #define ML_API __declspec(dllimport)
  #endif
#else
  // GCC / Clang — mark symbols as globally visible
  #define ML_API __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

// ---------------------------------------------------------------------------
// Basic Arithmetic
// ---------------------------------------------------------------------------
ML_API double  ml_add      (double a, double b);
ML_API double  ml_subtract (double a, double b);
ML_API double  ml_multiply (double a, double b);
ML_API double  ml_divide   (double a, double b);
ML_API double  ml_power    (double base, double exponent);
ML_API int32_t ml_modulo   (int32_t a, int32_t b);

// ---------------------------------------------------------------------------
// Trigonometric Functions
// ---------------------------------------------------------------------------
ML_API double  ml_sin   (double angle);
ML_API double  ml_cos   (double angle);
ML_API double  ml_tan   (double angle);
ML_API double  ml_arcsin(double value);
ML_API double  ml_arccos(double value);
ML_API double  ml_arctan(double value);
ML_API double  ml_arctan2(double y, double x);

// ---------------------------------------------------------------------------
// Hyperbolic Functions
// ---------------------------------------------------------------------------
ML_API double  ml_sinh(double value);
ML_API double  ml_cosh(double value);
ML_API double  ml_tanh(double value);

// ---------------------------------------------------------------------------
// Exponential and Logarithmic
// ---------------------------------------------------------------------------
ML_API double  ml_exp  (double value);
ML_API double  ml_ln   (double value);
ML_API double  ml_log10(double value);
ML_API double  ml_log2 (double value);
ML_API double  ml_logn (double base, double value);

// ---------------------------------------------------------------------------
// Root Functions
// ---------------------------------------------------------------------------
ML_API double  ml_sqrt    (double value);
ML_API double  ml_cuberoot(double value);
ML_API double  ml_nthroot (double value, int32_t n);

// ---------------------------------------------------------------------------
// Rounding Functions
// ---------------------------------------------------------------------------
ML_API int64_t ml_round(double value);
ML_API int64_t ml_floor(double value);
ML_API int64_t ml_ceil (double value);
ML_API int64_t ml_trunc(double value);
ML_API double  ml_frac (double value);

// ---------------------------------------------------------------------------
// Absolute Value and Sign
// ---------------------------------------------------------------------------
ML_API double  ml_abs (double value);
ML_API int32_t ml_sign(double value);

// ---------------------------------------------------------------------------
// Min / Max / Clamp
// ---------------------------------------------------------------------------
ML_API double  ml_min  (double a, double b);
ML_API double  ml_max  (double a, double b);
ML_API double  ml_clamp(double value, double minval, double maxval);

// ---------------------------------------------------------------------------
// Constants
// ---------------------------------------------------------------------------
ML_API double  ml_pi();
ML_API double  ml_e();
ML_API double  ml_goldenratio();

// ---------------------------------------------------------------------------
// Random
// ---------------------------------------------------------------------------
ML_API double  ml_random();
ML_API int32_t ml_random_range(int32_t min, int32_t max);

// ---------------------------------------------------------------------------
// Factorial and Combinatorics
// ---------------------------------------------------------------------------
ML_API int64_t ml_factorial  (int32_t n);
ML_API int64_t ml_permutation(int32_t n, int32_t r);
ML_API int64_t ml_combination(int32_t n, int32_t r);

// ---------------------------------------------------------------------------
// Angle Conversion
// ---------------------------------------------------------------------------
ML_API double  ml_degtorad(double degrees);
ML_API double  ml_radtodeg(double radians);

// ---------------------------------------------------------------------------
// Distance and Geometry
// ---------------------------------------------------------------------------
ML_API double  ml_distance2d   (double x1, double y1, double x2, double y2);
ML_API double  ml_distance3d   (double x1, double y1, double z1,
                                 double x2, double y2, double z2);
ML_API bool    ml_pointincircle(double px, double py,
                                 double cx, double cy, double radius);

// ---------------------------------------------------------------------------
// Number Properties
// ---------------------------------------------------------------------------
ML_API bool    ml_iseven (int32_t n);
ML_API bool    ml_isodd  (int32_t n);
ML_API bool    ml_isprime(int32_t n);
ML_API int32_t ml_gcd    (int32_t a, int32_t b);
ML_API int32_t ml_lcm    (int32_t a, int32_t b);

#ifdef __cplusplus
} // extern "C"
#endif