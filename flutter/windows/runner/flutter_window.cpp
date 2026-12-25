#include "flutter_window.h"

#include "jump_list.h"

#include <dwmapi.h>
#include <optional>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  flutter::MethodChannel<flutter::EncodableValue> counter(
      flutter_controller_->engine()->messenger(), "poketracker/counter",
      &flutter::StandardMethodCodec::GetInstance());
  // Keep the original display and maximized state when leaving compact mode.
  counter.SetMethodCallHandler(
      [this, saved = WINDOWPLACEMENT{}](const auto& call, auto result) mutable {
        const HWND window = GetHandle();
        if (call.method_name() == "compact" && !saved.length) {
          saved.length = sizeof(WINDOWPLACEMENT);
          if (!GetWindowPlacement(window, &saved)) {
            saved.length = 0;
            result->Error("placement", "Could not read window placement");
            return;
          }
          ShowWindow(window, SW_RESTORE);
          const int dpi = static_cast<int>(GetDpiForWindow(window));
          SetWindowPos(window, HWND_TOPMOST, 0, 0, MulDiv(360, dpi, 96),
                       MulDiv(320, dpi, 96), SWP_NOMOVE | SWP_NOACTIVATE);
        } else if (call.method_name() == "restore" && saved.length) {
          SetWindowPos(window, HWND_NOTOPMOST, 0, 0, 0, 0,
                       SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
          SetWindowPlacement(window, &saved);
          saved.length = 0;
        }
        result->Success();
      });

  flutter::MethodChannel<flutter::EncodableValue> look(
      flutter_controller_->engine()->messenger(), "poketracker/window",
      &flutter::StandardMethodCodec::GetInstance());
  // The title bar in the color of the app's sidebar (Windows 11).
  look.SetMethodCallHandler([this](const auto& call, auto result) {
    const auto* values = std::get_if<flutter::EncodableMap>(call.arguments());
    if (call.method_name() == "look" && values) {
      const auto dark = values->find(flutter::EncodableValue("dark"));
      const auto rgb = values->find(flutter::EncodableValue("color"));
      if (dark != values->end() && rgb != values->end()) {
        const BOOL is_dark = std::get<bool>(dark->second);
        const int64_t c = rgb->second.LongValue();
        const COLORREF color =
            RGB((c >> 16) & 0xff, (c >> 8) & 0xff, c & 0xff);
        DwmSetWindowAttribute(GetHandle(), 20, &is_dark, sizeof(is_dark));
        DwmSetWindowAttribute(GetHandle(), 35, &color, sizeof(color));
      }
    }
    result->Success();
  });

  shortcuts_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "poketracker/shortcuts",
      &flutter::StandardMethodCodec::GetInstance());
  shortcuts_->SetMethodCallHandler([](const auto& call, auto result) {
    if (call.method_name() == "sound") {
      const auto* kind = std::get_if<std::string>(call.arguments());
      PlayClick(kind && *kind == "high");
    } else if (const auto* list =
                   std::get_if<flutter::EncodableList>(call.arguments());
               list && call.method_name() == "set") {
      std::vector<std::pair<std::string, std::string>> items;
      for (const auto& entry : *list) {
        const auto* item = std::get_if<flutter::EncodableMap>(&entry);
        if (!item) continue;
        const auto id = item->find(flutter::EncodableValue("id"));
        const auto name = item->find(flutter::EncodableValue("name"));
        if (id == item->end() || name == item->end()) continue;
        items.emplace_back(std::get<std::string>(id->second),
                           std::get<std::string>(name->second));
      }
      SetJumpList(items);
    }
    result->Success();
  });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  shortcuts_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == WM_COPYDATA && shortcuts_) {
    const auto* data = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
    if (data && data->dwData == kShortcutMessage && data->cbData < 200) {
      shortcuts_->InvokeMethod(
          "run", std::make_unique<flutter::EncodableValue>(std::string(
                     static_cast<const char*>(data->lpData), data->cbData)));
      return TRUE;
    }
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
