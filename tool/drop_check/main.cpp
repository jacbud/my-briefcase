#include "file_drop_target.h"
#include <shlobj.h>
#include <iostream>

using flutter::EncodableValue;
using flutter::StandardMethodCodec;

struct Messenger final : flutter::BinaryMessenger {
  flutter::BinaryMessageHandler handler;
  mutable std::string path;
  void SetMessageHandler(const std::string&, flutter::BinaryMessageHandler h) override {
    handler = std::move(h);
  }
  void Send(const std::string&, const uint8_t* bytes, size_t size,
            flutter::BinaryReply) const override {
    auto call = StandardMethodCodec::GetInstance().DecodeMethodCall(bytes, size);
    if (call->method_name() == "drop") {
      auto& files = std::get<flutter::EncodableList>(*call->arguments());
      path = std::get<std::string>(files.at(0));
    }
  }
};

int wmain(int argc, wchar_t** argv) {
  if (argc != 2 || FAILED(OleInitialize(nullptr))) return 1;
  Messenger messenger;
  auto target = Microsoft::WRL::Make<FileDropTarget>(&messenger);
  Microsoft::WRL::ComPtr<IShellItem> item;
  Microsoft::WRL::ComPtr<IDataObject> object;
  if (FAILED(SHCreateItemFromParsingName(argv[1], nullptr, IID_PPV_ARGS(&item))) ||
      FAILED(item->BindToHandler(nullptr, BHID_DataObject, IID_PPV_ARGS(&object)))) return 2;
  DWORD effect = DROPEFFECT_COPY;
  target->DragEnter(object.Get(), 0, {}, &effect);
  if (effect != DROPEFFECT_NONE) return 3;
  auto enable = StandardMethodCodec::GetInstance().EncodeMethodCall(
      flutter::MethodCall<EncodableValue>("enable", std::make_unique<EncodableValue>(true)));
  messenger.handler(enable->data(), enable->size(), [](const uint8_t*,size_t){});
  effect = DROPEFFECT_COPY | DROPEFFECT_MOVE;
  target->DragEnter(object.Get(), 0, {}, &effect);
  if (effect != DROPEFFECT_COPY) return 4;
  target->Drop(object.Get(), 0, {}, &effect);
  if (effect != DROPEFFECT_COPY || messenger.path != Utf8FromUtf16(argv[1])) return 5;
  target->Detach();
  object.Reset();
  item.Reset();
  target.Reset();
  OleUninitialize();
  std::cout << "Native Windows Shell drop and UTF-8 conversion passed\n";
}
