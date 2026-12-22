#ifndef RUNNER_FILE_DROP_TARGET_H_
#define RUNNER_FILE_DROP_TARGET_H_

#include <windows.h>
#include <ole2.h>
#include <shellapi.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <wrl/implements.h>

#include "utils.h"

// Explorer supplies CF_HDROP as a list of UTF-16 paths. Only negotiate a copy.
class FileDropTarget final : public Microsoft::WRL::RuntimeClass<
    Microsoft::WRL::RuntimeClassFlags<Microsoft::WRL::ClassicCom>, IDropTarget> {
 public:
  explicit FileDropTarget(flutter::BinaryMessenger* messenger)
      : channel_(messenger, "mybriefcase/files",
                 &flutter::StandardMethodCodec::GetInstance()) {
    channel_.SetMethodCallHandler([this](const auto& call, auto result) {
      if (call.method_name() != "enable" || !call.arguments() ||
          !std::holds_alternative<bool>(*call.arguments())) {
        result->NotImplemented();
        return;
      }
      enabled_ = std::get<bool>(*call.arguments());
      if (!enabled_) entered_ = false;
      result->Success();
    });
  }

  void Detach() {
    enabled_ = entered_ = false;
    channel_.SetMethodCallHandler(nullptr);
  }

  HRESULT STDMETHODCALLTYPE DragEnter(IDataObject* object, DWORD, POINTL,
                                      DWORD* effect) override {
    entered_ = enabled_ && (*effect & DROPEFFECT_COPY) &&
               object->QueryGetData(&format_) == S_OK;
    *effect = entered_ ? DROPEFFECT_COPY : DROPEFFECT_NONE;
    if (entered_) channel_.InvokeMethod("enter", nullptr);
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragOver(DWORD, POINTL, DWORD* effect) override {
    *effect = entered_ ? (*effect & DROPEFFECT_COPY) : DROPEFFECT_NONE;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragLeave() override {
    if (entered_) channel_.InvokeMethod("leave", nullptr);
    entered_ = false;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE Drop(IDataObject* object, DWORD, POINTL,
                                 DWORD* effect) override {
    const bool copy = entered_ && (*effect & DROPEFFECT_COPY);
    *effect = DROPEFFECT_NONE;
    STGMEDIUM medium{};
    if (!copy || FAILED(object->GetData(&format_, &medium))) return DragLeave();
    flutter::EncodableList files;
    const auto drop = reinterpret_cast<HDROP>(medium.hGlobal);
    const UINT count = DragQueryFileW(drop, 0xffffffff, nullptr, 0);
    for (UINT i = 0; i < count; ++i) {
      const UINT length = DragQueryFileW(drop, i, nullptr, 0);
      if (!length || length > 32767) continue;
      std::vector<wchar_t> path(length + 1);
      if (DragQueryFileW(drop, i, path.data(), length + 1) == length) {
        files.emplace_back(Utf8FromUtf16(path.data()));
      }
    }
    ReleaseStgMedium(&medium);
    if (files.empty() || !entered_) return DragLeave();
    entered_ = false;
    channel_.InvokeMethod("drop",
        std::make_unique<flutter::EncodableValue>(std::move(files)));
    *effect = DROPEFFECT_COPY;
    return S_OK;
  }

 private:
  flutter::MethodChannel<flutter::EncodableValue> channel_;
  FORMATETC format_{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
  bool enabled_ = false;
  bool entered_ = false;
};
#endif
