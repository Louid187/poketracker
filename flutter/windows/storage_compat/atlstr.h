#pragma once
// Only the two conversions used by flutter_secure_storage_windows.
// Keep buffers alive for the lifetime of the conversion object.
#include <windows.h>
#include <string>

class CA2W {
  std::wstring buffer;
 public:
  wchar_t* m_psz;
  explicit CA2W(const char* text) {
    int count = MultiByteToWideChar(CP_ACP, 0, text, -1, nullptr, 0);
    buffer.resize(count);
    MultiByteToWideChar(CP_ACP, 0, text, -1, buffer.data(), count);
    m_psz = buffer.data();
  }
};

inline std::string CW2A(const wchar_t* text, UINT codePage = CP_ACP) {
  int count = WideCharToMultiByte(codePage, 0, text, -1, nullptr, 0, nullptr, nullptr);
  if (!count) return {};
  std::string result(count, '\0');
  WideCharToMultiByte(codePage, 0, text, -1, result.data(), count, nullptr, nullptr);
  result.pop_back();
  return result;
}
