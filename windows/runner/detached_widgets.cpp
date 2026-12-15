#include "detached_widgets.h"

#include <algorithm>
#include <dwmapi.h>
#include <flutter/standard_method_codec.h>
#include <utility>

#include "detached/drawing.h"
#include "detached/text.h"

using std::max;
using morrow::detached::ArgbToD2D;
using morrow::detached::D2DToColorRef;
using morrow::detached::LerpD2D;
using morrow::detached::NormalizeToCrLf;
using morrow::detached::NormalizeToLf;
using morrow::detached::SafeRelease;
using morrow::detached::Utf8ToWide;

namespace {

constexpr wchar_t kDetachedClassName[] = L"MORROW_DETACHED_WIDGET_WINDOW";

std::string ReadString(const flutter::EncodableMap& map, const char* key,
                       const std::string& fallback = "") {
  const auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (const auto* s = std::get_if<std::string>(&it->second)) return *s;
  return fallback;
}

bool HasKey(const flutter::EncodableMap& map, const char* key) {
  const auto it = map.find(flutter::EncodableValue(key));
  return it != map.end() && !it->second.IsNull();
}

bool ReadBool(const flutter::EncodableMap& map, const char* key, bool fallback) {
  const auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (const auto* b = std::get_if<bool>(&it->second)) return *b;
  return fallback;
}

double ReadDouble(const flutter::EncodableMap& map, const char* key,
                  double fallback) {
  const auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (const auto* d = std::get_if<double>(&it->second)) return *d;
  if (const auto* i = std::get_if<int32_t>(&it->second)) return *i;
  if (const auto* i64 = std::get_if<int64_t>(&it->second)) {
    return static_cast<double>(*i64);
  }
  return fallback;
}

int ReadInt(const flutter::EncodableMap& map, const char* key, int fallback) {
  const auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (const auto* i = std::get_if<int32_t>(&it->second)) return *i;
  if (const auto* i64 = std::get_if<int64_t>(&it->second)) {
    return static_cast<int>(*i64);
  }
  if (const auto* d = std::get_if<double>(&it->second)) {
    return static_cast<int>(*d);
  }
  return fallback;
}

uint32_t ReadUint32(const flutter::EncodableMap& map, const char* key,
                    uint32_t fallback) {
  const auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (const auto* i = std::get_if<int32_t>(&it->second)) {
    return static_cast<uint32_t>(*i);
  }
  if (const auto* i64 = std::get_if<int64_t>(&it->second)) {
    return static_cast<uint32_t>(*i64);
  }
  return fallback;
}

}  // namespace

DetachedWidgets::DetachedWidgets(HWND main_window,
                                 flutter::BinaryMessenger* messenger)
    : main_window_(main_window),
      channel_(std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, "morrow/detached_widgets",
          &flutter::StandardMethodCodec::GetInstance())) {
  EnsureD2DFactories();
  RegisterWindowClass();

  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "isSupported") {
          result->Success(flutter::EncodableValue(true));
          return;
        }
        const auto* args = call.arguments()
                               ? std::get_if<flutter::EncodableMap>(call.arguments())
                               : nullptr;
        if (call.method_name() == "openOrUpdate") {
          if (!args) {
            result->Error("invalid_args", "Expected a map for openOrUpdate.");
            return;
          }
          OpenOrUpdate(*args);
          result->Success();
          return;
        }
        if (call.method_name() == "openEditor") {
          if (!args) {
            result->Error("invalid_args", "Expected a map for openEditor.");
            return;
          }
          OpenEditor(*args);
          result->Success();
          return;
        }
        if (call.method_name() == "close") {
          if (!args) {
            result->Error("invalid_args", "Expected a map for close.");
            return;
          }
          CloseById(ReadString(*args, "id"));
          result->Success();
          return;
        }
        if (call.method_name() == "closeAll") {
          CloseAll();
          result->Success();
          return;
        }
        result->NotImplemented();
      });
}

DetachedWidgets::~DetachedWidgets() {
  CloseAll();
  channel_ = nullptr;
  SafeRelease(dc_target_);
  SafeRelease(dwrite_factory_);
  SafeRelease(d2d_factory_);
}

bool DetachedWidgets::EnsureD2DFactories() {
  if (!d2d_factory_) {
    D2D1CreateFactory(D2D1_FACTORY_TYPE_SINGLE_THREADED, &d2d_factory_);
  }
  if (!dwrite_factory_) {
    DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED, __uuidof(IDWriteFactory),
                        reinterpret_cast<IUnknown**>(&dwrite_factory_));
  }
  if (!dc_target_ && d2d_factory_) {
    const D2D1_RENDER_TARGET_PROPERTIES props = D2D1::RenderTargetProperties(
        D2D1_RENDER_TARGET_TYPE_DEFAULT,
        D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_IGNORE),
        96.0f, 96.0f, D2D1_RENDER_TARGET_USAGE_NONE,
        D2D1_FEATURE_LEVEL_DEFAULT);
    d2d_factory_->CreateDCRenderTarget(&props, &dc_target_);
  }
  return d2d_factory_ != nullptr && dwrite_factory_ != nullptr &&
         dc_target_ != nullptr;
}

void DetachedWidgets::RegisterWindowClass() {
  if (class_registered_) return;
  WNDCLASSEXW wc{};
  wc.cbSize = sizeof(wc);
  wc.style = CS_HREDRAW | CS_VREDRAW;
  wc.lpfnWndProc = DetachedWidgets::WndProc;
  wc.hInstance = GetModuleHandle(nullptr);
  wc.hCursor = LoadCursor(nullptr, IDC_ARROW);
  wc.lpszClassName = kDetachedClassName;
  if (RegisterClassExW(&wc) != 0 || GetLastError() == ERROR_CLASS_ALREADY_EXISTS) {
    class_registered_ = true;
  }
}

void DetachedWidgets::ApplyWindowChrome(DetachedWindow* win) {
  if (!win || !win->hwnd) return;
  const BOOL dark_mode = win->dark ? TRUE : FALSE;
  DwmSetWindowAttribute(win->hwnd, 20 /* DWMWA_USE_IMMERSIVE_DARK_MODE */,
                        &dark_mode, sizeof(dark_mode));
  const DWORD pref =
      win->corner_radius < 2.0f
          ? 1u
          : (win->corner_radius < 10.0f ? 3u : 2u);
  DwmSetWindowAttribute(win->hwnd, 33 /* DWMWA_WINDOW_CORNER_PREFERENCE */,
                        &pref, sizeof(pref));

  const D2D1_COLOR_F surface = ArgbToD2D(win->surface_argb, 1.0f);
  const D2D1_COLOR_F edge = ArgbToD2D(win->edge_argb);
  const COLORREF border_rgb =
      D2DToColorRef(LerpD2D(surface, edge, max(0.32f, edge.a), 1.0f));
  DwmSetWindowAttribute(win->hwnd, 34 /* DWMWA_BORDER_COLOR */, &border_rgb,
                        sizeof(border_rgb));

  const BYTE layer_alpha =
      win->is_solid
          ? static_cast<BYTE>(255)
          : static_cast<BYTE>(
                std::clamp(220.0f + win->frosted_opacity * 30.0f, 224.0f, 250.0f));
  SetLayeredWindowAttributes(win->hwnd, 0, layer_alpha, LWA_ALPHA);
}

void DetachedWidgets::UpdateTopmostFlag(DetachedWindow* win) {
  if (!win || !win->hwnd) return;
  SetWindowPos(win->hwnd, win->pinned ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0,
               0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
}

void DetachedWidgets::ReadThemeTokens(const flutter::EncodableMap& args,
                                      DetachedWindow* win) {
  win->dark = ReadBool(args, "dark", false);
  const uint32_t def_surface = win->dark ? 0xFF292634 : 0xFFFFFFFF;
  const uint32_t def_bg = win->dark ? 0xFF181720 : 0xFFF9F8FC;
  const uint32_t def_ink = win->dark ? 0xFFF0EDF8 : 0xFF302D43;
  const uint32_t def_muted = win->dark ? 0xFFB4AEC5 : 0xFF777184;
  const uint32_t def_accent = win->dark ? 0xFFC0AFFA : 0xFF7662BA;
  const uint32_t def_on_accent = win->dark ? 0xFF181720 : 0xFFFFFFFF;
  const uint32_t def_line = win->dark ? 0x22F0EDF8 : 0x16302D43;
  const uint32_t def_edge = win->dark ? 0x45FFFFFF : 0x38302D43;

  win->bg_argb = ReadUint32(args, "bgArgb", def_bg);
  win->surface_argb = ReadUint32(args, "surfaceArgb", def_surface);
  win->ink_argb = ReadUint32(args, "inkArgb", def_ink);
  win->muted_argb = ReadUint32(args, "mutedArgb", def_muted);
  win->accent_argb = ReadUint32(args, "accentArgb", def_accent);
  win->on_accent_argb = ReadUint32(args, "onAccentArgb", def_on_accent);
  win->line_argb = ReadUint32(args, "lineArgb", def_line);
  win->edge_argb = ReadUint32(args, "edgeArgb", def_edge);
  win->corner_radius = static_cast<float>(
      std::clamp(ReadDouble(args, "cornerRadius", 20.0), 0.0, 32.0));
  win->frosted_opacity = static_cast<float>(
      std::clamp(ReadDouble(args, "frostedOpacity", 0.88), 0.2, 1.0));
  win->is_solid = ReadBool(args, "isSolid", false);
  const std::string font = ReadString(args, "fontFamily");
  win->font_family = font.empty() ? L"Microsoft YaHei UI" : Utf8ToWide(font);
}

POINT DetachedWidgets::ComputeInitialPosition(const flutter::EncodableMap& args,
                                              int px_w, int px_h) {
  const int vx = GetSystemMetrics(SM_XVIRTUALSCREEN);
  const int vy = GetSystemMetrics(SM_YVIRTUALSCREEN);
  const int vw = max(640, GetSystemMetrics(SM_CXVIRTUALSCREEN));
  const int vh = max(480, GetSystemMetrics(SM_CYVIRTUALSCREEN));
  const int max_vx = vx + vw - px_w - 8;
  const int max_vy = vy + vh - px_h - 8;

  const UINT dpi = main_window_ ? GetDpiForWindow(main_window_) : 96;
  if (HasKey(args, "relX") && HasKey(args, "relY") && main_window_) {
    POINT origin{0, 0};
    ClientToScreen(main_window_, &origin);
    const int rel_x = MulDiv(ReadInt(args, "relX", 0), static_cast<int>(dpi), 96);
    const int rel_y = MulDiv(ReadInt(args, "relY", 0), static_cast<int>(dpi), 96);
    const int px =
        std::clamp(static_cast<int>(origin.x) + rel_x, vx + 8, max(vx + 8, max_vx));
    const int py =
        std::clamp(static_cast<int>(origin.y) + rel_y, vy + 8, max(vy + 8, max_vy));
    return POINT{px, py};
  }

  RECT work{vx, vy, vx + vw, vy + vh};
  if (main_window_) {
    HMONITOR mon = MonitorFromWindow(main_window_, MONITOR_DEFAULTTONEAREST);
    MONITORINFO mi{};
    mi.cbSize = sizeof(mi);
    if (GetMonitorInfoW(mon, &mi)) {
      work = mi.rcWork;
    }
  }

  const int cascade = static_cast<int>(max<size_t>(1, windows_.size()) - 1) * 32;
  int pos_x = static_cast<int>(work.right) - px_w - 28 - cascade;
  int pos_y = static_cast<int>(work.top) + 64 + cascade;

  RECT main_rect{};
  if (main_window_ && GetWindowRect(main_window_, &main_rect)) {
    const int gap = 16;
    if (main_rect.right + gap + px_w <= work.right - 8) {
      pos_x = static_cast<int>(main_rect.right) + gap;
      pos_y = static_cast<int>(main_rect.top) + 48 + cascade;
    } else if (main_rect.left - gap - px_w >= work.left + 8) {
      pos_x = static_cast<int>(main_rect.left) - gap - px_w;
      pos_y = static_cast<int>(main_rect.top) + 48 + cascade;
    }
  }

  pos_x = std::clamp(pos_x, vx + 8, max(vx + 8, max_vx));
  pos_y = std::clamp(pos_y, vy + 8, max(vy + 8, max_vy));
  return POINT{pos_x, pos_y};
}

void DetachedWidgets::OpenOrUpdate(const flutter::EncodableMap& args) {
  const std::string id = ReadString(args, "id");
  if (id.empty()) return;

  auto& slot = windows_[id];
  const bool creating = (slot == nullptr || !IsWindow(slot->hwnd));
  if (creating) {
    slot = std::make_unique<DetachedWindow>();
    slot->id = id;
    slot->owner = this;
  }

  DetachedWindow* win = slot.get();
  win->kind = ReadString(args, "kind", "timer");
  win->title = Utf8ToWide(ReadString(args, "title", "Morrow"));
  win->primary_text = Utf8ToWide(ReadString(args, "primaryText"));
  win->secondary_text = Utf8ToWide(ReadString(args, "secondaryText"));
  win->badge_text = Utf8ToWide(ReadString(args, "badgeText"));
  win->progress = std::clamp(ReadDouble(args, "progress", 0.0), 0.0, 1.0);
  win->running = ReadBool(args, "running", false);
  const bool next_pinned = ReadBool(args, "pinned", true);
  const bool pin_changed = (!creating && next_pinned != win->pinned);
  win->pinned = next_pinned;
  ReadThemeTokens(args, win);

  if (creating) {
    const int req_w = std::clamp(ReadInt(args, "width", 320), 240, 640);
    const int req_h = std::clamp(ReadInt(args, "height", 205), 150, 480);
    const UINT dpi = main_window_ ? GetDpiForWindow(main_window_) : 96;
    const int px_w = MulDiv(req_w, static_cast<int>(dpi), 96);
    const int px_h = MulDiv(req_h, static_cast<int>(dpi), 96);
    const POINT pos = ComputeInitialPosition(args, px_w, px_h);

    const DWORD ex_style =
        WS_EX_TOOLWINDOW | WS_EX_LAYERED | (win->pinned ? WS_EX_TOPMOST : 0);
    win->hwnd = CreateWindowExW(
        ex_style, kDetachedClassName, win->title.c_str(),
        WS_POPUP | WS_THICKFRAME | WS_CLIPCHILDREN, pos.x, pos.y, px_w, px_h,
        nullptr, nullptr, GetModuleHandle(nullptr), win);
    if (win->hwnd) {
      ApplyWindowChrome(win);
      ShowWindow(win->hwnd, SW_SHOWNOACTIVATE);
      UpdateWindow(win->hwnd);
    }
  } else {
    ApplyWindowChrome(win);
    if (pin_changed) UpdateTopmostFlag(win);
    InvalidateRect(win->hwnd, nullptr, FALSE);
  }
}

void DetachedWidgets::OpenEditor(const flutter::EncodableMap& args) {
  const std::string id = ReadString(args, "id");
  if (id.empty()) return;

  auto& slot = windows_[id];
  const bool creating = (slot == nullptr || !IsWindow(slot->hwnd));
  if (creating) {
    slot = std::make_unique<DetachedWindow>();
    slot->id = id;
    slot->owner = this;
  }

  DetachedWindow* win = slot.get();
  win->kind = "editor";
  win->title = Utf8ToWide(ReadString(args, "windowTitle", "Morrow Studio"));
  const bool theme_only = ReadBool(args, "updateThemeOnly", false);
  const bool next_pinned = ReadBool(args, "pinned", true);
  const bool pin_changed = (!creating && next_pinned != win->pinned);
  win->pinned = next_pinned;
  ReadThemeTokens(args, win);

  if (creating || !theme_only) {
    win->category = ReadString(args, "category", "灵感");
    win->preview_mode = ReadBool(args, "previewMode", false);
    win->card_title = Utf8ToWide(ReadString(args, "title"));
    win->card_body = NormalizeToLf(Utf8ToWide(ReadString(args, "description")));
    win->card_todos = NormalizeToLf(Utf8ToWide(ReadString(args, "todos")));
    win->preview_scroll = 0.0f;
  }

  if (creating) {
    const int req_w = std::clamp(ReadInt(args, "width", 580), 420, 1200);
    const int req_h = std::clamp(ReadInt(args, "height", 500), 360, 960);
    const UINT dpi = main_window_ ? GetDpiForWindow(main_window_) : 96;
    const int px_w = MulDiv(req_w, static_cast<int>(dpi), 96);
    const int px_h = MulDiv(req_h, static_cast<int>(dpi), 96);
    const POINT pos = ComputeInitialPosition(args, px_w, px_h);

    const DWORD ex_style =
        WS_EX_APPWINDOW | WS_EX_LAYERED | (win->pinned ? WS_EX_TOPMOST : 0);
    win->hwnd = CreateWindowExW(
        ex_style, kDetachedClassName, win->title.c_str(),
        WS_POPUP | WS_THICKFRAME | WS_CLIPCHILDREN, pos.x, pos.y, px_w, px_h,
        nullptr, nullptr, GetModuleHandle(nullptr), win);
    if (win->hwnd) {
      CreateEditorControls(win, win->card_title, NormalizeToCrLf(win->card_body),
                           NormalizeToCrLf(win->card_todos));
      RefreshEditorFontsAndTheme(win);
      LayoutEditorControls(win);
      SyncEditControlVisibility(win);
      ApplyWindowChrome(win);
      SetWindowPos(win->hwnd, win->pinned ? HWND_TOPMOST : HWND_TOP, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);
      BringWindowToTop(win->hwnd);
      SetForegroundWindow(win->hwnd);
      if (!win->preview_mode && win->title_edit) {
        SetFocus(win->title_edit);
        win->focused_edit = win->title_edit;
      } else {
        win->focused_edit = nullptr;
      }
      UpdateWindow(win->hwnd);
    }
  } else {
    RefreshEditorFontsAndTheme(win);
    ApplyWindowChrome(win);
    if (!theme_only) {
      SyncEditControlVisibility(win);
    }
    if (pin_changed) UpdateTopmostFlag(win);
    SetWindowTextW(win->hwnd, win->title.c_str());
    RedrawWindow(win->hwnd, nullptr, nullptr,
                 RDW_INVALIDATE | RDW_UPDATENOW | RDW_ALLCHILDREN);
  }
}

void DetachedWidgets::CloseById(const std::string& id) {
  const auto it = windows_.find(id);
  if (it == windows_.end()) return;
  auto owned = std::move(it->second);
  windows_.erase(it);
  HWND hwnd = owned ? owned->hwnd : nullptr;
  if (owned) {
    owned->owner = nullptr;
    owned->hwnd = nullptr;
  }
  if (hwnd && IsWindow(hwnd)) {
    SetWindowLongPtrW(hwnd, GWLP_USERDATA, 0);
    DestroyWindow(hwnd);
  }
  DestroyWindowResources(owned.get());
}

void DetachedWidgets::CloseAll() {
  auto old = std::move(windows_);
  windows_.clear();
  for (auto& pair : old) {
    if (!pair.second) continue;
    HWND hwnd = pair.second->hwnd;
    pair.second->owner = nullptr;
    pair.second->hwnd = nullptr;
    if (hwnd && IsWindow(hwnd)) {
      SetWindowLongPtrW(hwnd, GWLP_USERDATA, 0);
      DestroyWindow(hwnd);
    }
    DestroyWindowResources(pair.second.get());
  }
}

void DetachedWidgets::EmitAction(const std::string& id,
                                 const std::string& action) {
  if (!channel_) return;
  flutter::EncodableMap payload{
      {flutter::EncodableValue("id"), flutter::EncodableValue(id)},
      {flutter::EncodableValue("action"), flutter::EncodableValue(action)},
  };
  channel_->InvokeMethod("onWidgetAction",
                         std::make_unique<flutter::EncodableValue>(payload));
}
