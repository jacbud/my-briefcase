#include "flutter_window.h"

#include <optional>

#include "flutter/generated_plugin_registrant.h"

namespace {
constexpr UINT_PTR kAlertTimer = 4701;
void ClearAlert(HWND hwnd) {
  KillTimer(hwnd, kAlertTimer);
  NOTIFYICONDATAW icon{};
  icon.cbSize = sizeof(icon);
  icon.hWnd = hwnd;
  icon.uID = 1;
  Shell_NotifyIconW(NIM_DELETE, &icon);
}

bool Notify(HWND hwnd, const std::string& message) {
  ClearAlert(hwnd);
  NOTIFYICONDATAW icon{};
  icon.cbSize = sizeof(icon);
  icon.hWnd = hwnd;
  icon.uID = 1;
  icon.uFlags = NIF_ICON;
  icon.hIcon = LoadIconW(nullptr, IDI_INFORMATION);
  if (!Shell_NotifyIconW(NIM_ADD, &icon)) return false;
  icon.uFlags = NIF_INFO;
  icon.dwInfoFlags = NIIF_INFO;
  wcscpy_s(icon.szInfoTitle, L"MyBriefcase");
  int size = MultiByteToWideChar(CP_UTF8, 0, message.c_str(), -1, nullptr, 0);
  if (size > 0) {
    std::wstring text(size, L'\0');
    MultiByteToWideChar(CP_UTF8, 0, message.c_str(), -1, text.data(), size);
    wcsncpy_s(icon.szInfo, text.c_str(), _TRUNCATE);
  }
  if (!Shell_NotifyIconW(NIM_MODIFY, &icon) ||
      !SetTimer(hwnd, kAlertTimer, 30000, nullptr)) {
    ClearAlert(hwnd);
    return false;
  }
  return true;
}
}  // namespace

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
  flutter::MethodChannel<flutter::EncodableValue> alerts(
      flutter_controller_->engine()->messenger(), "mybriefcase/alerts",
      &flutter::StandardMethodCodec::GetInstance());
  alerts.SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() != "notify" || !call.arguments() ||
        !std::holds_alternative<std::string>(*call.arguments())) {
      result->NotImplemented();
    } else if (Notify(GetHandle(), std::get<std::string>(*call.arguments()))) {
      result->Success();
    } else {
      result->Error("unavailable");
    }
  });
  drop_window_ = flutter_controller_->view()->GetNativeWindow();
  SetChildContent(drop_window_);
  drop_target_ = Microsoft::WRL::Make<FileDropTarget>(
      flutter_controller_->engine()->messenger());
  if (!drop_target_ || FAILED(RegisterDragDrop(drop_window_, drop_target_.Get()))) {
    OutputDebugStringW(L"MyBriefcase: Windows file drop unavailable.\n");
    drop_window_ = nullptr;
  }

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
  ClearAlert(GetHandle());
  if (drop_target_) {
    drop_target_->Detach();
    if (drop_window_) RevokeDragDrop(drop_window_);
    drop_target_.Reset();
    drop_window_ = nullptr;
  }
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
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
    case WM_TIMER:
      if (wparam == kAlertTimer) {
        ClearAlert(hwnd);
        return 0;
      }
      break;
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
