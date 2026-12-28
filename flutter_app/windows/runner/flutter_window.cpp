#include "flutter_window.h"

#include <optional>
#include <flutter/standard_method_codec.h>
#include <shobjidl.h>
#include <string>
#include "utils.h"
#include "resource.h"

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
  SetupWindowChannel();
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    // Set both window icon sizes explicitly instead of relying on a class fallback.
    const UINT dpi = GetDpiForWindow(GetHandle());
    HINSTANCE instance = GetModuleHandle(nullptr);
    for (const auto size : {ICON_SMALL, ICON_BIG}) {
      const int cx = GetSystemMetricsForDpi(size == ICON_SMALL ? SM_CXSMICON : SM_CXICON, dpi);
      const int cy = GetSystemMetricsForDpi(size == ICON_SMALL ? SM_CYSMICON : SM_CYICON, dpi);
      HICON icon = static_cast<HICON>(LoadImageW(instance, MAKEINTRESOURCEW(IDI_APP_ICON),
          IMAGE_ICON, cx, cy, LR_SHARED));
      if (icon) SendMessageW(GetHandle(), WM_SETICON, size, reinterpret_cast<LPARAM>(icon));
    }
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  window_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == WM_CLOSE && !allow_close_ && window_channel_) {
    if (!close_pending_) {
      close_pending_ = true;
      window_channel_->InvokeMethod("closeRequested", nullptr);
      return 0;
    }
    allow_close_ = true;
  }
  if (message == WM_GETMINMAXINFO) {
    auto* limits = reinterpret_cast<MINMAXINFO*>(lparam);
    const UINT dpi = GetDpiForWindow(hwnd);
    limits->ptMinTrackSize.x = MulDiv(720, dpi, 96);
    limits->ptMinTrackSize.y = MulDiv(480, dpi, 96);
    return 0;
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

void FlutterWindow::SetFullscreen(bool enabled) {
  if (enabled == fullscreen_) return;
  HWND hwnd = GetHandle();
  if (enabled) {
    saved_style_ = static_cast<DWORD>(GetWindowLongPtr(hwnd, GWL_STYLE));
    GetWindowPlacement(hwnd, &saved_placement_);
    MONITORINFO monitor{sizeof(MONITORINFO)};
    if (!GetMonitorInfo(MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST), &monitor)) return;
    SetWindowLongPtr(hwnd, GWL_STYLE, saved_style_ & ~WS_OVERLAPPEDWINDOW);
    SetWindowPos(hwnd, HWND_TOP, monitor.rcMonitor.left, monitor.rcMonitor.top,
                 monitor.rcMonitor.right - monitor.rcMonitor.left,
                 monitor.rcMonitor.bottom - monitor.rcMonitor.top,
                 SWP_NOOWNERZORDER | SWP_FRAMECHANGED);
  } else {
    SetWindowLongPtr(hwnd, GWL_STYLE, saved_style_);
    SetWindowPlacement(hwnd, &saved_placement_);
    SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOOWNERZORDER | SWP_FRAMECHANGED);
  }
  fullscreen_ = enabled;
}

void FlutterWindow::SetupWindowChannel() {
  using flutter::EncodableValue;
  using flutter::EncodableList;
  using flutter::EncodableMap;
  window_channel_ = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      flutter_controller_->engine()->messenger(), "extended_gallery/window",
      &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "windowIconReady") {
      const UINT dpi = GetDpiForWindow(GetHandle());
      bool ready = true;
      for (const auto size : {ICON_SMALL, ICON_BIG}) {
        const int cx = GetSystemMetricsForDpi(size == ICON_SMALL ? SM_CXSMICON : SM_CXICON, dpi);
        const int cy = GetSystemMetricsForDpi(size == ICON_SMALL ? SM_CYSMICON : SM_CYICON, dpi);
        HICON expected = static_cast<HICON>(LoadImageW(GetModuleHandle(nullptr),
            MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON, cx, cy, LR_SHARED));
        ready = ready && expected && reinterpret_cast<HICON>(SendMessageW(
            GetHandle(), WM_GETICON, size, 0)) == expected;
      }
      result->Success(EncodableValue(ready));
      return;
    }
    if (call.method_name() == "setFullscreen") {
      const auto* value = call.arguments() ? std::get_if<bool>(call.arguments()) : nullptr;
      if (!value) { result->Error("argument", "Expected a boolean"); return; }
      SetFullscreen(*value);
      result->Success();
      return;
    }
    if (call.method_name() == "destroy") {
      allow_close_ = true;
      result->Success();
      PostMessage(GetHandle(), WM_CLOSE, 0, 0);
      return;
    }
    if (call.method_name() == "chooseFolders") {
      IFileOpenDialog* dialog = nullptr;
      HRESULT hr = CoCreateInstance(CLSID_FileOpenDialog, nullptr, CLSCTX_INPROC_SERVER,
                                    IID_PPV_ARGS(&dialog));
      if (FAILED(hr)) { result->Error("dialog", "Could not open folder picker"); return; }
      DWORD options = 0;
      dialog->GetOptions(&options);
      dialog->SetOptions(options | FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM | FOS_ALLOWMULTISELECT);
      std::string title = "Select photo folders";
      const auto* args = call.arguments() ? std::get_if<EncodableMap>(call.arguments()) : nullptr;
      if (args) {
        const auto item = args->find(EncodableValue("title"));
        if (item != args->end()) {
          const auto* text = std::get_if<std::string>(&item->second);
          if (text) title = *text;
        }
      }
      const int count = MultiByteToWideChar(CP_UTF8, 0, title.data(), static_cast<int>(title.size()), nullptr, 0);
      std::wstring wide_title(count, L'\0');
      MultiByteToWideChar(CP_UTF8, 0, title.data(), static_cast<int>(title.size()), wide_title.data(), count);
      dialog->SetTitle(wide_title.c_str());
      hr = dialog->Show(GetHandle());
      EncodableList folders;
      if (SUCCEEDED(hr)) {
        IShellItemArray* items = nullptr;
        if (SUCCEEDED(dialog->GetResults(&items))) {
          DWORD size = 0;
          items->GetCount(&size);
          for (DWORD index = 0; index < size; ++index) {
            IShellItem* item = nullptr;
            if (SUCCEEDED(items->GetItemAt(index, &item))) {
              PWSTR path = nullptr;
              if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &path))) {
                folders.emplace_back(Utf8FromUtf16(path));
                CoTaskMemFree(path);
              }
              item->Release();
            }
          }
          items->Release();
        }
      }
      dialog->Release();
      if (FAILED(hr) && hr != HRESULT_FROM_WIN32(ERROR_CANCELLED)) {
        result->Error("dialog", "Could not read folder selection");
      } else {
        result->Success(EncodableValue(folders));
      }
      return;
    }
    result->NotImplemented();
  });
}
