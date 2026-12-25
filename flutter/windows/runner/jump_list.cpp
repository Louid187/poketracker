#include "jump_list.h"

#include <mmsystem.h>
#include <objbase.h>
#include <propkey.h>
#include <propvarutil.h>
#include <shlobj.h>
#include <wrl/client.h>

#include <cmath>
#include <cstring>

using Microsoft::WRL::ComPtr;

namespace {

std::wstring Wide(const std::string& text) {
  const int length = MultiByteToWideChar(
      CP_UTF8, 0, text.data(), static_cast<int>(text.size()), nullptr, 0);
  std::wstring wide(length, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()),
                      wide.data(), length);
  return wide;
}

std::wstring OwnPath() {
  wchar_t path[MAX_PATH];
  const DWORD length = GetModuleFileNameW(nullptr, path, MAX_PATH);
  return std::wstring(path, length);
}

BOOL CALLBACK FindApp(HWND window, LPARAM found) {
  wchar_t name[64];
  if (!GetClassNameW(window, name, 64) ||
      wcscmp(name, L"FLUTTER_RUNNER_WIN32_WINDOW") != 0) {
    return TRUE;
  }
  // Other Flutter apps have the same class: it has to be this program.
  DWORD id = 0;
  GetWindowThreadProcessId(window, &id);
  const HANDLE process =
      OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, id);
  if (!process) return TRUE;
  wchar_t path[MAX_PATH];
  DWORD length = MAX_PATH;
  const bool same = QueryFullProcessImageNameW(process, 0, path, &length) &&
                    _wcsicmp(path, OwnPath().c_str()) == 0;
  CloseHandle(process);
  if (!same) return TRUE;
  *reinterpret_cast<HWND*>(found) = window;
  return FALSE;
}

}  // namespace

void SetJumpList(
    const std::vector<std::pair<std::string, std::string>>& items) {
  ComPtr<ICustomDestinationList> list;
  if (FAILED(CoCreateInstance(CLSID_DestinationList, nullptr,
                              CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&list)))) {
    return;
  }
  if (items.empty()) {
    list->DeleteList(nullptr);
    return;
  }
  UINT slots = 0;
  ComPtr<IObjectArray> removed;
  ComPtr<IObjectCollection> tasks;
  if (FAILED(list->BeginList(&slots, IID_PPV_ARGS(&removed))) ||
      FAILED(CoCreateInstance(CLSID_EnumerableObjectCollection, nullptr,
                              CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&tasks)))) {
    return;
  }
  const std::wstring path = OwnPath();
  for (const auto& [id, name] : items) {
    ComPtr<IShellLinkW> link;
    ComPtr<IPropertyStore> store;
    if (FAILED(CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&link))) ||
        FAILED(link.As(&store))) {
      continue;
    }
    link->SetPath(path.c_str());
    link->SetArguments((L"--shortcut=" + Wide(id)).c_str());
    link->SetIconLocation(path.c_str(), 0);
    PROPVARIANT title;
    if (FAILED(InitPropVariantFromString(Wide(name).c_str(), &title))) continue;
    store->SetValue(PKEY_Title, title);
    store->Commit();
    PropVariantClear(&title);
    tasks->AddObject(link.Get());
  }
  ComPtr<IObjectArray> array;
  if (SUCCEEDED(tasks.As(&array)) && SUCCEEDED(list->AddUserTasks(array.Get()))) {
    list->CommitList();
  }
}

bool HandToOpenApp(const std::vector<std::string>& arguments) {
  const std::string start = "--shortcut=";
  for (const auto& argument : arguments) {
    if (argument.compare(0, start.size(), start) != 0) continue;
    HWND window = nullptr;
    EnumWindows(FindApp, reinterpret_cast<LPARAM>(&window));
    if (!window) return false;
    const std::string id = argument.substr(start.size());
    COPYDATASTRUCT data = {kShortcutMessage, static_cast<DWORD>(id.size()),
                           const_cast<char*>(id.data())};
    if (IsIconic(window)) ShowWindow(window, SW_RESTORE);
    SetForegroundWindow(window);
    DWORD_PTR result = 0;
    return SendMessageTimeoutW(window, WM_COPYDATA, 0,
                               reinterpret_cast<LPARAM>(&data), SMTO_ABORTIFHUNG,
                               3000, &result) != 0;
  }
  return false;
}

void PlayClick(bool high) {
  // Two short sounds made once and kept: PlaySound reads them while it plays.
  constexpr int kRate = 22050, kCount = 440;
  static std::string sounds[2];
  std::string& wave = sounds[high ? 1 : 0];
  if (wave.empty()) {
    const auto number = [&wave](uint32_t value, int bytes) {
      for (int i = 0; i < bytes; i++) {
        wave.push_back(static_cast<char>((value >> (8 * i)) & 0xff));
      }
    };
    wave += "RIFF";
    number(36 + kCount * 2, 4);
    wave += "WAVEfmt ";
    number(16, 4);
    number(1, 2);
    number(1, 2);
    number(kRate, 4);
    number(kRate * 2, 4);
    number(2, 2);
    number(16, 2);
    wave += "data";
    number(kCount * 2, 4);
    const double tone = high ? 2400.0 : 1100.0;
    for (int i = 0; i < kCount; i++) {
      const double t = static_cast<double>(i) / kRate;
      const double value = std::sin(6.283185307 * tone * t) * std::exp(-t * 320);
      number(static_cast<uint16_t>(static_cast<int16_t>(value * 9000)), 2);
    }
  }
  PlaySoundW(reinterpret_cast<LPCWSTR>(wave.data()), nullptr,
             SND_MEMORY | SND_ASYNC | SND_NODEFAULT);
}
