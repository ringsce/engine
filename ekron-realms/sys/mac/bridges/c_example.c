// Plain C example bridge - see bridges.md (repo root) for the pattern this
// follows: compile with the system's real C compiler (not tools/kcc - see
// bridges.md for why), expose a flat extern "C" ABI, load dynamically from
// Pascal via game/qcommon/nativebridge.pas. No engine headers needed; this
// is a standalone template, not an engine feature.

int c_bridge_add(int a, int b) {
    return a + b;
}

double c_bridge_dot3(const double *a, const double *b) {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}
