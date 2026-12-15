// Opt-in native regression. Run on a private desktop without switching the
// interactive desktop. Only the Flutter transport is replaced by a loopback.
#include "detached_widgets.h"

#include <flutter/standard_method_codec.h>
#include <windowsx.h>

#include <cstdio>
#include <cstdlib>
#include <utility>

namespace {

using Value = flutter::EncodableValue;
using Map = flutter::EncodableMap;
using Bytes = std::vector<uint8_t>;
constexpr char kChannel[] = "morrow/detached_widgets";
constexpr wchar_t kWindowClass[] = L"MORROW_DETACHED_WIDGET_WINDOW";

void Check(bool condition, const char* message) {
  if (!condition) {
    std::fprintf(stderr, "FAIL: %s\n", message);
    std::exit(1);
  }
}

class Loopback final : public flutter::BinaryMessenger {
 public:
  void SetMessageHandler(const std::string& channel,
                         flutter::BinaryMessageHandler handler) override {
    Check(channel == kChannel, "registered channel");
    handler_ = std::move(handler);
  }

  void Send(const std::string& channel, const uint8_t* data, size_t size,
            flutter::BinaryReply) const override {
    Check(channel == kChannel, "outgoing channel");
    auto event = codec_.DecodeMethodCall(data, size);
    Check(event && event->arguments(), "decodable outgoing event");
    auto payload = std::get_if<Map>(event->arguments());
    Check(payload != nullptr, "event payload");
    events.emplace_back(event->method_name(), *payload);
  }

  Bytes Call(const std::string& name, const Value& args = Value()) {
    flutter::MethodCall<Value> call(name, std::make_unique<Value>(args));
    auto bytes = codec_.EncodeMethodCall(call);
    int replies = 0;
    Bytes reply;
    handler_(bytes->data(), bytes->size(),
             [&](const uint8_t* result, size_t size) {
               ++replies;
               if (size) reply.assign(result, result + size);
             });
    Check(replies == 1, "one synchronous reply per call");
    return reply;
  }

  void ExpectOk(const std::string& name, const Map& args = {}) {
    Check(Call(name, Value(args)) == *codec_.EncodeSuccessEnvelope(),
          name.c_str());
  }

  mutable std::vector<std::pair<std::string, Map>> events;

 private:
  const flutter::StandardMethodCodec& codec_ =
      flutter::StandardMethodCodec::GetInstance();
  flutter::BinaryMessageHandler handler_;
};

HWND Window(const wchar_t* title) {
  HWND hwnd = FindWindowW(kWindowClass, title);
  Check(hwnd && GetWindowThreadProcessId(hwnd, nullptr) == GetCurrentThreadId(),
        "private window belongs to the test thread");
  Check(IsWindowVisible(hwnd) != FALSE, "window visibility");
  RedrawWindow(hwnd, nullptr, nullptr,
               RDW_INVALIDATE | RDW_UPDATENOW | RDW_ALLCHILDREN);
  return hwnd;
}

std::wstring Edit(HWND window, int id) {
  wchar_t text[256]{};
  HWND control = GetDlgItem(window, id);
  Check(control && IsWindowVisible(control), "visible edit control");
  Check(GetWindowTextW(control, text, 256) > 0, "read native text");
  return text;
}

void Exercise() {
  Loopback bus;
  DetachedWidgets widgets(nullptr, &bus);
  const auto& codec = flutter::StandardMethodCodec::GetInstance();
  const Value yes(true);
  Check(bus.Call("isSupported") == *codec.EncodeSuccessEnvelope(&yes),
        "support response");
  Check(bus.Call("missing").empty(), "unknown method");
  Check(bus.Call("openEditor") ==
            *codec.EncodeErrorEnvelope("invalid_args",
                                       "Expected a map for openEditor."),
        "reject non-map editor request");

  Map timer{{Value("id"), Value("clock")},
            {Value("pinned"), Value(false)},
            {Value("title"), Value("Clock")}};
  bus.ExpectOk("openOrUpdate", timer);
  HWND clock = Window(L"Clock");
  Check(!(GetWindowLongPtrW(clock, GWL_EXSTYLE) & WS_EX_TOPMOST),
        "unpinned clock");
  timer[Value("pinned")] = Value(true);
  bus.ExpectOk("openOrUpdate", timer);
  Check(Window(L"Clock") == clock &&
            (GetWindowLongPtrW(clock, GWL_EXSTYLE) & WS_EX_TOPMOST),
        "update in place");
  SendMessageW(clock, WM_CLOSE, 0, 0);
  Check(!IsWindow(clock) && bus.events.size() == 1 &&
            bus.events[0].first == "onWidgetAction" &&
            bus.events[0].second.at(Value("id")) == Value("clock") &&
            bus.events[0].second.at(Value("action")) == Value("dock"),
        "native close docks the clock");

  Map card{{Value("id"), Value("note")},
           {Value("windowTitle"), Value("Card")},
           {Value("title"), Value("标题 😀")},
           {Value("description"), Value("  one\ntwo\rthree  ")},
           {Value("category"), Value("任务")},
           {Value("todos"), Value("a\r\nb")}};
  bus.ExpectOk("openEditor", card);
  HWND editor = Window(L"Card");
  Check(Edit(editor, 4101) == L"标题 😀", "UTF-8 title");
  Check(Edit(editor, 4102) == L"  one\r\ntwo\r\nthree  ", "native CRLF");
  Check(Edit(editor, 4103) == L"a\r\nb", "native checklist");
  Check(SetDlgItemTextW(editor, 4102, L"  本地\r\nedit 😀  ") != FALSE,
        "write synthetic text");
  Map theme{{Value("id"), Value("note")},
            {Value("windowTitle"), Value("Themed")},
            {Value("updateThemeOnly"), Value(true)},
            {Value("dark"), Value(true)}};
  bus.ExpectOk("openEditor", theme);
  Check(Window(L"Themed") == editor &&
            Edit(editor, 4102) == L"  本地\r\nedit 😀  ",
        "theme update preserves edits");
  RECT rect{};
  Check(GetClientRect(editor, &rect) != FALSE, "editor bounds");
  // Hit the center of the painted preview pill, in client coordinates.
  // Exercise both paint paths and the native hit map without desktop input.
  const int dpi = static_cast<int>(GetDpiForWindow(editor));
  Check(dpi > 0, "editor DPI");
  const LPARAM toggle =
      MAKELPARAM(rect.right - MulDiv(151, dpi, 96), MulDiv(31, dpi, 96));
  Check(RedrawWindow(editor, nullptr, nullptr, RDW_INVALIDATE | RDW_UPDATENOW),
        "paint editor actions");
  SendMessageW(editor, WM_LBUTTONUP, 0, toggle);
  Check(!IsWindowVisible(GetDlgItem(editor, 4102)) && bus.events.size() == 1,
        "preview button hides controls without committing");
  SendMessageW(editor, WM_LBUTTONUP, 0, toggle);
  Check(Edit(editor, 4102) == L"  本地\r\nedit 😀  " && bus.events.size() == 1,
        "preview round trip retains unsaved text");
  POINT corner{1, 1};
  ClientToScreen(editor, &corner);
  Check(SendMessageW(editor, WM_NCHITTEST, 0,
                     MAKELPARAM(corner.x, corner.y)) == HTTOPLEFT,
        "resize border");
  SendMessageW(editor, WM_CLOSE, 0, 0);
  Check(!IsWindow(editor) && bus.events.size() == 2 &&
            bus.events.back().first == "onEditorAction",
        "native editor close");
  const Map expected{{Value("id"), Value("note")},
                     {Value("action"), Value("close")},
                     {Value("title"), Value("标题 😀")},
                     {Value("description"), Value("  本地\nedit 😀  ")},
                     {Value("category"), Value("任务")},
                     {Value("todos"), Value("a\nb")}};
  Check(bus.events.back().second == expected, "complete close payload");

  card[Value("previewMode")] = Value(true);
  bus.ExpectOk("openEditor", card);
  HWND preview = Window(L"Card");
  HWND body = GetDlgItem(preview, 4102);
  Check(body && !IsWindowVisible(body), "preview hides the editor");
  SendMessageW(preview, WM_MOUSEWHEEL, MAKEWPARAM(0, -WHEEL_DELTA), 0);
  bus.ExpectOk("close", {{Value("id"), Value("note")}});
  Check(!IsWindow(preview) && bus.events.size() == 2, "silent close by ID");
  bus.ExpectOk("openOrUpdate", timer);
  bus.ExpectOk("openEditor", card);
  HWND first = Window(L"Clock");
  HWND second = Window(L"Card");
  bus.ExpectOk("closeAll");
  Check(!IsWindow(first) && !IsWindow(second) && bus.events.size() == 2,
        "close all releases both windows without duplicate events");
}

}  // namespace

int wmain(int argc, wchar_t** argv) {
  constexpr wchar_t kPrefix[] = L"MorrowDetachedTest-";
  if (argc == 2) {
    const std::wstring expected(argv[1]);
    wchar_t current[256]{};
    DWORD bytes = 0;
    Check(expected.starts_with(kPrefix) &&
              GetUserObjectInformationW(GetThreadDesktop(GetCurrentThreadId()),
                                        UOI_NAME, current, sizeof(current),
                                        &bytes) &&
              current == expected,
          "child must run on the private desktop");
    Exercise();
    Check(!FindWindowW(kWindowClass, nullptr), "no remaining test windows");
    return 0;
  }
  Check(argc == 1, "unexpected arguments");
  // Windows graphics helper threads can own desktop handles until process
  // exit. Only the child attaches to the desktop, which is never displayed.
  std::wstring name = kPrefix + std::to_wstring(GetCurrentProcessId()) +
                      L"-" + std::to_wstring(GetTickCount64());
  HDESK desktop = CreateDesktopW(name.c_str(), nullptr, nullptr, 0,
                                DESKTOP_CREATEWINDOW | DESKTOP_READOBJECTS |
                                    DESKTOP_WRITEOBJECTS | DESKTOP_ENUMERATE,
                                nullptr);
  Check(desktop != nullptr, "private desktop required");
  std::wstring path(32768, L'\0');
  DWORD length = GetModuleFileNameW(nullptr, path.data(),
                                    static_cast<DWORD>(path.size()));
  Check(length > 0 && length < path.size(), "resolve current test binary");
  path.resize(length);
  std::wstring command = L"\"" + path + L"\" " + name;
  STARTUPINFOW startup{};
  startup.cb = sizeof(startup);
  startup.lpDesktop = name.data();
  PROCESS_INFORMATION child{};
  Check(CreateProcessW(path.c_str(), command.data(), nullptr, nullptr, FALSE,
                       0, nullptr, nullptr, &startup, &child) != FALSE,
        "start isolated test");
  CloseHandle(child.hThread);
  DWORD code = 1;
  const DWORD wait = WaitForSingleObject(child.hProcess, 60000);
  if (wait == WAIT_TIMEOUT) {
    TerminateProcess(child.hProcess, 1);
    WaitForSingleObject(child.hProcess, 5000);
  }
  Check(wait == WAIT_OBJECT_0 && GetExitCodeProcess(child.hProcess, &code),
        "isolated test did not complete within 60 seconds");
  CloseHandle(child.hProcess);
  Check(CloseDesktop(desktop) != FALSE, "release private desktop");
  Check(code == 0, "isolated test passed");
  std::puts("PASS: detached widgets, native editor, preview and close events");
  return 0;
}
