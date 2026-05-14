#pragma once

/*
 * mathlib.h
 * Converted from mathlib.pas (Free Pascal unit MathLib) to C++.
 *
 * Declares TMathLib — a comprehensive math library for Kayte Lang.
 * All methods are static, matching Pascal's "class function" convention.
 */

#include <cstdint>
#include <vector>

class TMathLib {
public:
    // -----------------------------------------------------------------------
    // Basic Arithmetic
    // -----------------------------------------------------------------------
    static double  add      (double a, double b);
    static double  subtract (double a, double b);
    static double  multiply (double a, double b);
    static double  divide   (double a, double b);   // throws on b == 0
    static int     modulo   (int a, int b);          // throws on b == 0
    static double  power    (double base, double exponent);

    // -----------------------------------------------------------------------
    // Trigonometric Functions
    // -----------------------------------------------------------------------
    static double  sin   (double angle);
    static double  cos   (double angle);
    static double  tan   (double angle);
    static double  arcSin(double value);
    static double  arcCos(double value);
    static double  arcTan(double value);
    static double  arcTan2(double y, double x);

    // -----------------------------------------------------------------------
    // Hyperbolic Functions
    // -----------------------------------------------------------------------
    static double  sinH(double value);
    static double  cosH(double value);
    static double  tanH(double value);

    // -----------------------------------------------------------------------
    // Exponential and Logarithmic Functions
    // -----------------------------------------------------------------------
    static double  exp  (double value);
    static double  ln   (double value);    // throws on value <= 0
    static double  log10(double value);   // throws on value <= 0
    static double  log2 (double value);   // throws on value <= 0
    static double  logN (double base, double value); // throws on bad params

    // -----------------------------------------------------------------------
    // Root Functions
    // -----------------------------------------------------------------------
    static double  sqrt    (double value);              // throws on value < 0
    static double  cubeRoot(double value);              // handles negatives
    static double  nthRoot (double value, int n);       // throws on bad params

    // -----------------------------------------------------------------------
    // Rounding Functions
    // -----------------------------------------------------------------------
    static int64_t round  (double value);
    static double  roundTo(double value, int digits);   // mirrors Pascal RoundTo
    static int64_t floor  (double value);
    static int64_t ceil   (double value);
    static int64_t trunc  (double value);
    static double  frac   (double value);

    // -----------------------------------------------------------------------
    // Absolute Value and Sign
    // -----------------------------------------------------------------------
    static double  abs (double value);
    static int     sign(double value);   // returns -1, 0, or +1

    // -----------------------------------------------------------------------
    // Min / Max / Clamp
    // -----------------------------------------------------------------------
    static double  minValue(double a, double b);
    static double  maxValue(double a, double b);
    static double  clamp   (double value, double minVal, double maxVal);

    // -----------------------------------------------------------------------
    // Mathematical Constants
    // -----------------------------------------------------------------------
    static double  pi();
    static double  e();
    static double  goldenRatio();

    // -----------------------------------------------------------------------
    // Statistical Functions  (open array → std::vector<double>)
    // -----------------------------------------------------------------------
    static double  average (const std::vector<double>& values); // throws if empty
    static double  sum     (const std::vector<double>& values);
    static double  variance(const std::vector<double>& values); // throws if < 2 elements
    static double  stdDev  (const std::vector<double>& values);
    static double  median  (const std::vector<double>& values); // throws if empty

    // -----------------------------------------------------------------------
    // Random Number Functions
    // -----------------------------------------------------------------------
    static double  random();                        // [0.0, 1.0)
    static int     random(int range);              // [0, range)   throws if range <= 0
    static int     randomRange(int min, int max);  // [min, max]   throws if min >= max

    // -----------------------------------------------------------------------
    // Factorial and Combinatorics
    // -----------------------------------------------------------------------
    static int64_t factorial   (int n);          // throws on n < 0 or n > 20
    static int64_t permutation (int n, int r);   // throws on bad params
    static int64_t combination (int n, int r);   // throws on bad params

    // -----------------------------------------------------------------------
    // Angle Conversion
    // -----------------------------------------------------------------------
    static double  degToRad(double degrees);
    static double  radToDeg(double radians);

    // -----------------------------------------------------------------------
    // Distance and Geometry
    // -----------------------------------------------------------------------
    static double  distance2D    (double x1, double y1,
                                   double x2, double y2);
    static double  distance3D    (double x1, double y1, double z1,
                                   double x2, double y2, double z2);
    static bool    pointInCircle (double px, double py,
                                   double cx, double cy, double radius);

    // -----------------------------------------------------------------------
    // Number Properties
    // -----------------------------------------------------------------------
    static bool    isEven(int n);
    static bool    isOdd (int n);
    static bool    isPrime(int n);
    static int     gcd(int a, int b);
    static int     lcm(int a, int b);

private:
    // Non-instantiable — all methods are static (mirrors Pascal class functions)
    TMathLib() = delete;
};