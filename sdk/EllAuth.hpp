#pragma once
// EllAuth.hpp - Drop-in KeyAuth-compatible C++ client for your Netlify ELL Auth panel (WinHTTP)
// Link with: winhttp.lib

#include <windows.h>
#include <winhttp.h>
#include <string>
#pragma comment(lib, "winhttp.lib")

namespace EllAuth {
    class api {
    public:
        std::string name, ownerid, version;
        std::wstring host = L"YOUR-SITE-NAME.netlify.app";
        std::wstring path = L"/api/1.2/";
        std::string sessionid;
        struct { bool success = false; std::string message; } response;

        api(std::string n, std::string oid, std::string ver)
            : name(std::move(n)), ownerid(std::move(oid)), version(std::move(ver)) {}

        void init() {
            post("type=init&ver=" + version + "&name=" + name + "&ownerid=" + ownerid);
        }

        void license(const std::string& key) {
            if (sessionid.empty()) init();
            post("type=license&key=" + key + "&hwid=" + hwid() + "&sessionid=" + sessionid + "&name=" + name + "&ownerid=" + ownerid);
        }

        void login(const std::string& user, const std::string& pass) {
            if (sessionid.empty()) init();
            post("type=login&username=" + user + "&pass=" + pass + "&hwid=" + hwid() + "&sessionid=" + sessionid + "&name=" + name + "&ownerid=" + ownerid);
        }

    private:
        static std::string hwid() {
            DWORD serial = 0;
            GetVolumeInformationA("C:\\", nullptr, 0, &serial, nullptr, nullptr, nullptr, 0);
            char buf[32]; sprintf_s(buf, "%08X", serial);
            return buf;
        }

        static std::string extractJson(const std::string& j, const std::string& key) {
            std::string pat = "\"" + key + "\":\"";
            size_t p = j.find(pat);
            if (p == std::string::npos) return "";
            p += pat.size();
            size_t e = j.find('"', p);
            return (e == std::string::npos) ? "" : j.substr(p, e - p);
        }

        void post(const std::string& body) {
            response.success = false; response.message = "Connection failed";
            HINTERNET hS = WinHttpOpen(L"EllAuth/1.0", WINHTTP_ACCESS_TYPE_DEFAULT_PROXY, nullptr, nullptr, 0);
            if (!hS) return;
            HINTERNET hC = WinHttpConnect(hS, host.c_str(), INTERNET_DEFAULT_HTTPS_PORT, 0);
            if (hC) {
                HINTERNET hR = WinHttpOpenRequest(hC, L"POST", path.c_str(), nullptr, nullptr, nullptr, WINHTTP_FLAG_SECURE);
                if (hR) {
                    LPCWSTR hdr = L"Content-Type: application/x-www-form-urlencoded\r\n";
                    if (WinHttpSendRequest(hR, hdr, -1L, (LPVOID)body.data(), (DWORD)body.size(), (DWORD)body.size(), 0)
                        && WinHttpReceiveResponse(hR, nullptr)) {
                        std::string out; DWORD sz = 0;
                        while (WinHttpQueryDataAvailable(hR, &sz) && sz > 0) {
                            std::string chunk(sz, '\0'); DWORD rd = 0;
                            WinHttpReadData(hR, &chunk[0], sz, &rd);
                            out.append(chunk.data(), rd);
                        }
                        response.success = (out.find("\"success\":true") != std::string::npos);
                        response.message = extractJson(out, "message");
                        std::string sid = extractJson(out, "sessionid");
                        if (!sid.empty()) sessionid = sid;
                    }
                    WinHttpCloseHandle(hR);
                }
                WinHttpCloseHandle(hC);
            }
            WinHttpCloseHandle(hS);
        }
    };
}
