#include "serverRegistration.h"

#include <iostream>
#include <string>
#include <curl/curl.h>

// ── CURL write callback ───────────────────────────────────────────────────────
// Named static function — safer than a lambda for curl_easy_setopt WRITEFUNCTION.
// Some older libcurl versions reject non-capturing lambdas as C function pointers
// even though the C++ standard permits implicit conversion.
static size_t curlWriteCallback(char *data, size_t size, size_t nmemb,
                                std::string *out)
{
    if (out) {
        out->append(data, size * nmemb);
        return size * nmemb;
    }
    return 0;
}

// ── URL-encode a single field value ──────────────────────────────────────────
// Delegates to libcurl so special characters (spaces, @, +, …) are percent-
// encoded correctly on every platform.
static std::string urlEncode(CURL *curl, const std::string &value)
{
    char *encoded = curl_easy_escape(curl, value.c_str(),
                                     static_cast<int>(value.size()));
    std::string result = encoded ? std::string(encoded) : value;
    curl_free(encoded);
    return result;
}

// ── HTTP POST helper ──────────────────────────────────────────────────────────
std::string performPostRequest(const std::string &url,
                               const std::string &postFields)
{
    CURL *curl = curl_easy_init();
    std::string response;

    if (!curl) {
        std::cerr << "[srv] curl_easy_init() failed\n";
        return response;
    }

    curl_easy_setopt(curl, CURLOPT_URL,            url.c_str());
    curl_easy_setopt(curl, CURLOPT_POSTFIELDS,     postFields.c_str());
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION,  curlWriteCallback);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA,      &response);

    // TLS — always verify in production
    curl_easy_setopt(curl, CURLOPT_SSL_VERIFYPEER, 1L);
    curl_easy_setopt(curl, CURLOPT_SSL_VERIFYHOST, 2L);

    // Timeout guards so a dead server does not stall the engine
    curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, 10L);
    curl_easy_setopt(curl, CURLOPT_TIMEOUT,        30L);

    CURLcode res = curl_easy_perform(curl);
    if (res != CURLE_OK) {
        std::cerr << "[srv] CURL error: " << curl_easy_strerror(res) << "\n";
    }

    curl_easy_cleanup(curl);
    return response;
}

// ── Register a new client account ────────────────────────────────────────────
bool registerClient(const std::string &username, const std::string &password)
{
    const std::string url = "https://ringscejs.gleentech.com/register";

    CURL *tmp = curl_easy_init();
    const std::string fields =
    "username=" + urlEncode(tmp, username) +
    "&password=" + urlEncode(tmp, password);
    curl_easy_cleanup(tmp);

    const std::string response = performPostRequest(url, fields);
    if (response == "OK") {
        std::cout << "[srv] Registration successful!\n";
        return true;
    }
    std::cerr << "[srv] Registration failed: " << response << "\n";
    return false;
}

// ── Validate (log in) an existing client ─────────────────────────────────────
bool validateClient(const std::string &username, const std::string &password)
{
    const std::string url = "https://ringscejs.gleentech.com/validate";

    CURL *tmp = curl_easy_init();
    const std::string fields =
    "username=" + urlEncode(tmp, username) +
    "&password=" + urlEncode(tmp, password);
    curl_easy_cleanup(tmp);

    const std::string response = performPostRequest(url, fields);
    if (response == "OK") {
        std::cout << "[srv] Login successful!\n";
        return true;
    }
    std::cerr << "[srv] Login failed: " << response << "\n";
    return false;
}
