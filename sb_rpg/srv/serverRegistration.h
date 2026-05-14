#ifndef SERVER_REGISTRATION_H
#define SERVER_REGISTRATION_H

#include <string>

// ── RingsCE server API ────────────────────────────────────────────────────────
// All functions use libcurl to communicate with ringscejs.gleentech.com.
// Link with: CURL::libcurl  (find_package(CURL REQUIRED) in CMakeLists.txt)
// ─────────────────────────────────────────────────────────────────────────────

// Low-level HTTP POST — returns the raw response body string.
std::string performPostRequest(const std::string &url,
                               const std::string &postFields);

// Register a new player account. Returns true on "OK" response.
bool registerClient(const std::string &username, const std::string &password);

// Validate (log in) an existing player account. Returns true on "OK" response.
bool validateClient(const std::string &username, const std::string &password);

#endif // SERVER_REGISTRATION_H
