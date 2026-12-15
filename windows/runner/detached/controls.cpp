#include "../detached_widgets.h"

#include <algorithm>
#include <cmath>
#include <windowsx.h>

#include "drawing.h"
#include "text.h"

using std::max;
using morrow::detached::ArgbToD2D;
using morrow::detached::D2DToColorRef;
using morrow::detached::LerpD2D;
using morrow::detached::NormalizeToCrLf;
using morrow::detached::NormalizeToLf;
using morrow::detached::WideToUtf8;

namespace {

constexpr int kBaseResizeBorder = 8;
constexpr int kTitleEditId = 4101;
constexpr int kBodyEditId = 4102;
constexpr int kTodosEditId = 4103;

std::wstring ReadEditText(HWND edit) {
  if (!edit || !IsWindow(edit)) return {};
  const int len = GetWindowTextLengthW(edit);
  if (len <= 0) return {};
  std::wstring buf(static_cast<size_t>(len) + 1, L'\0');
  const int copied = GetWindowTextW(edit, buf.data(), len + 1);
  if (copied <= 0) return {};
  buf.resize(static_cast<size_t>(copied));
  return NormalizeToLf(buf);
}

int WheelDeltaToScrollLines(short delta) {
  if (delta == 0) return 0;
  int lines = static_cast<int>(-std::lround(static_cast<double>(delta) / 40.0));
  if (lines == 0) lines = (delta > 0 ? -1 : 1);
  return lines;
}

LRESULT CALLBACK EditWheelSubclassProc(HWND hwnd, UINT message, WPARAM wparam,
                                       LPARAM lparam) {
  WNDPROC orig =
      reinterpret_cast<WNDPROC>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
  if (message == WM_MOUSEWHEEL) {
    POINT pt{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
    RECT rc{};
    GetWindowRect(hwnd, &rc);
    const bool is_multiline =
        (GetWindowLongPtrW(hwnd, GWL_STYLE) & ES_MULTILINE) != 0;
    if (is_multiline && PtInRect(&rc, pt)) {
      const int lines = WheelDeltaToScrollLines(GET_WHEEL_DELTA_WPARAM(wparam));
      if (lines != 0) {
        SendMessageW(hwnd, EM_LINESCROLL, 0, static_cast<LPARAM>(lines));
      }
      return 0;
    }
    if (HWND parent = GetParent(hwnd)) {
      return SendMessageW(parent, WM_MOUSEWHEEL, wparam, lparam);
    }
    return 0;
  }
  if (message == WM_NCDESTROY) {
    SetWindowLongPtrW(hwnd, GWLP_USERDATA, 0);
  }
  return orig ? CallWindowProcW(orig, hwnd, message, wparam, lparam)
              : DefWindowProcW(hwnd, message, wparam, lparam);
}

void SubclassEditForWheel(HWND ctrl) {
  if (!ctrl) return;
  const LONG_PTR prev = SetWindowLongPtrW(
      ctrl, GWLP_WNDPROC, reinterpret_cast<LONG_PTR>(EditWheelSubclassProc));
  SetWindowLongPtrW(ctrl, GWLP_USERDATA, prev);
}

}  // namespace

void DetachedWidgets::CreateEditorControls(DetachedWindow* win,
                                           const std::wstring& init_title,
                                           const std::wstring& init_body,
                                           const std::wstring& init_todos) {
  if (!win || !win->hwnd) return;
  HINSTANCE hinst = GetModuleHandle(nullptr);
  // No WS_VSCROLL on edit boxes: mouse-wheel scrolling works natively without
  // showing a classic grey Windows scrollbar track along the right edge.
  win->title_edit = CreateWindowExW(
      0, L"EDIT", init_title.c_str(),
      WS_CHILD | WS_TABSTOP | ES_AUTOHSCROLL, 0, 0, 100, 28, win->hwnd,
      reinterpret_cast<HMENU>(static_cast<INT_PTR>(kTitleEditId)), hinst,
      nullptr);
  win->body_edit = CreateWindowExW(
      0, L"EDIT", init_body.c_str(),
      WS_CHILD | WS_TABSTOP | ES_MULTILINE | ES_AUTOVSCROLL | ES_WANTRETURN,
      0, 0, 100, 120, win->hwnd,
      reinterpret_cast<HMENU>(static_cast<INT_PTR>(kBodyEditId)), hinst,
      nullptr);
  win->todos_edit = CreateWindowExW(
      0, L"EDIT", init_todos.c_str(),
      WS_CHILD | WS_TABSTOP | ES_MULTILINE | ES_AUTOVSCROLL | ES_WANTRETURN,
      0, 0, 100, 72, win->hwnd,
      reinterpret_cast<HMENU>(static_cast<INT_PTR>(kTodosEditId)), hinst,
      nullptr);
  SubclassEditForWheel(win->title_edit);
  SubclassEditForWheel(win->body_edit);
  SubclassEditForWheel(win->todos_edit);
}

void DetachedWidgets::SyncEditControlVisibility(DetachedWindow* win) {
  if (!win) return;
  const int show_cmd = win->preview_mode ? SW_HIDE : SW_SHOW;
  if (win->title_edit) ShowWindow(win->title_edit, show_cmd);
  if (win->body_edit) ShowWindow(win->body_edit, show_cmd);
  if (win->todos_edit) ShowWindow(win->todos_edit, show_cmd);
}

void DetachedWidgets::ToggleEditorPreview(DetachedWindow* win) {
  if (!win || !win->hwnd) return;
  if (win->preview_mode) {
    if (win->title_edit) SetWindowTextW(win->title_edit, win->card_title.c_str());
    if (win->body_edit) {
      SetWindowTextW(win->body_edit, NormalizeToCrLf(win->card_body).c_str());
    }
    if (win->todos_edit) {
      SetWindowTextW(win->todos_edit, NormalizeToCrLf(win->card_todos).c_str());
    }
    win->preview_mode = false;
    LayoutEditorControls(win);
    SyncEditControlVisibility(win);
    if (win->title_edit) {
      SetFocus(win->title_edit);
      win->focused_edit = win->title_edit;
    }
  } else {
    win->card_title = ReadEditText(win->title_edit);
    win->card_body = ReadEditText(win->body_edit);
    win->card_todos = ReadEditText(win->todos_edit);
    win->preview_mode = true;
    win->preview_scroll = 0.0f;
    win->focused_edit = nullptr;
    SyncEditControlVisibility(win);
  }
  RedrawWindow(win->hwnd, nullptr, nullptr,
               RDW_INVALIDATE | RDW_UPDATENOW | RDW_ALLCHILDREN);
}

void DetachedWidgets::RefreshEditorFontsAndTheme(DetachedWindow* win) {
  if (!win || !win->hwnd) return;
  const int dpi = static_cast<int>(GetDpiForWindow(win->hwnd));
  if (win->ui_font) {
    DeleteObject(win->ui_font);
    win->ui_font = nullptr;
  }
  if (win->title_font) {
    DeleteObject(win->title_font);
    win->title_font = nullptr;
  }
  if (win->edit_bg_brush) {
    DeleteObject(win->edit_bg_brush);
    win->edit_bg_brush = nullptr;
  }

  const wchar_t* face =
      win->font_family.empty() ? L"Microsoft YaHei UI" : win->font_family.c_str();
  win->ui_font = CreateFontW(
      -MulDiv(13, dpi, 96), 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE,
      DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
      CLEARTYPE_QUALITY, DEFAULT_PITCH | FF_DONTCARE, face);
  win->title_font = CreateFontW(
      -MulDiv(17, dpi, 96), 0, 0, 0, FW_SEMIBOLD, FALSE, FALSE, FALSE,
      DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
      CLEARTYPE_QUALITY, DEFAULT_PITCH | FF_DONTCARE, face);

  const D2D1_COLOR_F surface = ArgbToD2D(win->surface_argb, 1.0f);
  const D2D1_COLOR_F bg = ArgbToD2D(win->bg_argb, 1.0f);
  const D2D1_COLOR_F ink = ArgbToD2D(win->ink_argb, 1.0f);
  const D2D1_COLOR_F edit_fill =
      LerpD2D(surface, bg, win->dark ? 0.35f : 0.12f, 1.0f);

  win->edit_bg_color = D2DToColorRef(edit_fill);
  win->edit_fg_color = D2DToColorRef(ink);
  win->edit_bg_brush = CreateSolidBrush(win->edit_bg_color);

  if (win->title_edit && win->title_font) {
    SendMessageW(win->title_edit, WM_SETFONT,
                 reinterpret_cast<WPARAM>(win->title_font), TRUE);
  }
  if (win->body_edit && win->ui_font) {
    SendMessageW(win->body_edit, WM_SETFONT,
                 reinterpret_cast<WPARAM>(win->ui_font), TRUE);
  }
  if (win->todos_edit && win->ui_font) {
    SendMessageW(win->todos_edit, WM_SETFONT,
                 reinterpret_cast<WPARAM>(win->ui_font), TRUE);
  }
}

DetachedWidgets::EditorLayout DetachedWidgets::ComputeEditorLayout(
    int w, int h, int dpi) const {
  auto dp = [dpi](int px) { return MulDiv(px, dpi, 96); };
  EditorLayout layout;
  layout.pad = dp(20);
  const int inner_w = max(120, w - layout.pad * 2);
  const int title_y = dp(98);
  const int title_h = dp(38);
  const int body_label_y = title_y + title_h + dp(10);
  const int body_y = body_label_y + dp(20);
  const int btm_h = dp(30);
  const int btm_y = h - layout.pad - btm_h;
  const int todos_gap = dp(14);
  const int todos_label_h = dp(20);
  const int todos_h = std::clamp(h / 5, dp(52), dp(120));
  const int todos_y = max(body_y + dp(84) + dp(10) + todos_label_h,
                          btm_y - todos_gap - todos_h);
  const int todos_label_y = todos_y - todos_label_h;
  const int body_h = max(dp(72), todos_label_y - dp(10) - body_y);

  const int inset_x = dp(12);
  const int inset_y = dp(8);
  layout.title_box =
      RECT{layout.pad, title_y, layout.pad + inner_w, title_y + title_h};
  layout.title_edit =
      RECT{layout.pad + inset_x, title_y + dp(6),
           layout.pad + inner_w - inset_x, title_y + title_h - dp(6)};
  layout.body_label =
      RECT{layout.pad, body_label_y, layout.pad + inner_w, body_y - dp(2)};
  layout.body_box =
      RECT{layout.pad, body_y, layout.pad + inner_w, body_y + body_h};
  layout.body_edit =
      RECT{layout.pad + inset_x, body_y + inset_y,
           layout.pad + inner_w - inset_x, body_y + body_h - inset_y};
  layout.todos_label =
      RECT{layout.pad, todos_label_y, layout.pad + inner_w, todos_y - dp(2)};
  layout.todos_box =
      RECT{layout.pad, todos_y, layout.pad + inner_w, todos_y + todos_h};
  layout.todos_edit =
      RECT{layout.pad + inset_x, todos_y + inset_y,
           layout.pad + inner_w - inset_x, todos_y + todos_h - inset_y};
  layout.btm_y = btm_y;
  layout.btm_h = btm_h;
  return layout;
}

void DetachedWidgets::LayoutEditorControls(DetachedWindow* win) {
  if (!win || !win->hwnd || win->kind != "editor") return;
  RECT rc{};
  GetClientRect(win->hwnd, &rc);
  const int w = static_cast<int>(max(240L, rc.right - rc.left));
  const int h = static_cast<int>(max(240L, rc.bottom - rc.top));
  const int dpi = static_cast<int>(GetDpiForWindow(win->hwnd));
  const EditorLayout layout = ComputeEditorLayout(w, h, dpi);

  auto place = [](HWND ctrl, const RECT& r) {
    if (!ctrl) return;
    MoveWindow(ctrl, r.left, r.top, max(40L, r.right - r.left),
               max(18L, r.bottom - r.top), TRUE);
  };
  place(win->title_edit, layout.title_edit);
  place(win->body_edit, layout.body_edit);
  place(win->todos_edit, layout.todos_edit);
}

void DetachedWidgets::DestroyWindowResources(DetachedWindow* win) {
  if (!win) return;
  if (win->ui_font) {
    DeleteObject(win->ui_font);
    win->ui_font = nullptr;
  }
  if (win->title_font) {
    DeleteObject(win->title_font);
    win->title_font = nullptr;
  }
  if (win->edit_bg_brush) {
    DeleteObject(win->edit_bg_brush);
    win->edit_bg_brush = nullptr;
  }
}

void DetachedWidgets::EmitEditorAction(DetachedWindow* win,
                                       const std::string& action) {
  if (!channel_ || !win) return;
  if (!win->preview_mode) {
    win->card_title = ReadEditText(win->title_edit);
    win->card_body = ReadEditText(win->body_edit);
    win->card_todos = ReadEditText(win->todos_edit);
  }
  flutter::EncodableMap payload{
      {flutter::EncodableValue("id"), flutter::EncodableValue(win->id)},
      {flutter::EncodableValue("action"), flutter::EncodableValue(action)},
      {flutter::EncodableValue("title"),
       flutter::EncodableValue(WideToUtf8(win->card_title))},
      {flutter::EncodableValue("description"),
       flutter::EncodableValue(WideToUtf8(win->card_body))},
      {flutter::EncodableValue("category"),
       flutter::EncodableValue(win->category)},
      {flutter::EncodableValue("todos"),
       flutter::EncodableValue(WideToUtf8(win->card_todos))},
  };
  channel_->InvokeMethod("onEditorAction",
                         std::make_unique<flutter::EncodableValue>(payload));
}

LRESULT CALLBACK DetachedWidgets::WndProc(HWND hwnd, UINT message,
                                          WPARAM wparam, LPARAM lparam) {
  DetachedWindow* win =
      reinterpret_cast<DetachedWindow*>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
  if (message == WM_NCCREATE) {
    const auto* cs = reinterpret_cast<CREATESTRUCTW*>(lparam);
    win = reinterpret_cast<DetachedWindow*>(cs->lpCreateParams);
    SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(win));
    return DefWindowProcW(hwnd, message, wparam, lparam);
  }
  if (!win) return DefWindowProcW(hwnd, message, wparam, lparam);

  switch (message) {
    case WM_NCCALCSIZE:
      if (wparam == TRUE) return 0;
      break;
    case WM_ERASEBKGND:
      return 1;
    case WM_GETMINMAXINFO: {
      auto* mmi = reinterpret_cast<MINMAXINFO*>(lparam);
      const float scale = static_cast<float>(GetDpiForWindow(hwnd)) / 96.0f;
      if (win->kind == "editor") {
        mmi->ptMinTrackSize.x = static_cast<LONG>(420.0f * scale);
        mmi->ptMinTrackSize.y = static_cast<LONG>(360.0f * scale);
        mmi->ptMaxTrackSize.x = static_cast<LONG>(1600.0f * scale);
        mmi->ptMaxTrackSize.y = static_cast<LONG>(1100.0f * scale);
      } else {
        mmi->ptMinTrackSize.x = static_cast<LONG>(240.0f * scale);
        mmi->ptMinTrackSize.y = static_cast<LONG>(150.0f * scale);
        mmi->ptMaxTrackSize.x = static_cast<LONG>(760.0f * scale);
        mmi->ptMaxTrackSize.y = static_cast<LONG>(640.0f * scale);
      }
      return 0;
    }
    case WM_SIZE:
      if (win->owner && win->kind == "editor") {
        win->owner->LayoutEditorControls(win);
      }
      RedrawWindow(hwnd, nullptr, nullptr,
                   RDW_INVALIDATE | RDW_UPDATENOW | RDW_ALLCHILDREN);
      return 0;
    case WM_DPICHANGED: {
      const auto* suggested = reinterpret_cast<const RECT*>(lparam);
      if (suggested) {
        SetWindowPos(hwnd, nullptr, suggested->left, suggested->top,
                     suggested->right - suggested->left,
                     suggested->bottom - suggested->top,
                     SWP_NOZORDER | SWP_NOACTIVATE);
      }
      if (win->owner && win->kind == "editor") {
        win->owner->RefreshEditorFontsAndTheme(win);
        win->owner->LayoutEditorControls(win);
      }
      RedrawWindow(hwnd, nullptr, nullptr,
                   RDW_INVALIDATE | RDW_UPDATENOW | RDW_ALLCHILDREN);
      return 0;
    }
    case WM_CTLCOLOREDIT: {
      if (win->kind == "editor" && win->edit_bg_brush) {
        HDC hdc = reinterpret_cast<HDC>(wparam);
        SetTextColor(hdc, win->edit_fg_color);
        SetBkColor(hdc, win->edit_bg_color);
        return reinterpret_cast<LRESULT>(win->edit_bg_brush);
      }
      break;
    }
    case WM_COMMAND: {
      if (win->kind == "editor") {
        const WORD notify = HIWORD(wparam);
        HWND ctrl = reinterpret_cast<HWND>(lparam);
        if (notify == EN_SETFOCUS &&
            (ctrl == win->title_edit || ctrl == win->body_edit ||
             ctrl == win->todos_edit)) {
          win->focused_edit = ctrl;
          InvalidateRect(hwnd, nullptr, FALSE);
          return 0;
        }
        if (notify == EN_KILLFOCUS && win->focused_edit == ctrl) {
          win->focused_edit = nullptr;
          InvalidateRect(hwnd, nullptr, FALSE);
          return 0;
        }
      }
      break;
    }
    case WM_MOUSEWHEEL: {
      if (win->kind == "editor" && win->preview_mode) {
        const short delta = GET_WHEEL_DELTA_WPARAM(wparam);
        const float step =
            -static_cast<float>(delta) / 120.0f * 36.0f;
        win->preview_scroll =
            std::clamp(win->preview_scroll + step, 0.0f, win->preview_max_scroll);
        InvalidateRect(hwnd, nullptr, FALSE);
        return 0;
      }
      if (win->kind == "editor" && !win->preview_mode && win->owner) {
        RECT rc{};
        GetClientRect(hwnd, &rc);
        const int w = static_cast<int>(max(240L, rc.right - rc.left));
        const int h = static_cast<int>(max(240L, rc.bottom - rc.top));
        const int dpi = static_cast<int>(GetDpiForWindow(hwnd));
        const EditorLayout layout = win->owner->ComputeEditorLayout(w, h, dpi);
        POINT pt{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
        ScreenToClient(hwnd, &pt);

        HWND target = nullptr;
        if (win->todos_edit && PtInRect(&layout.todos_box, pt)) {
          target = win->todos_edit;
        } else if (win->body_edit && PtInRect(&layout.body_box, pt)) {
          target = win->body_edit;
        } else if (GetFocus() == win->todos_edit && win->todos_edit) {
          target = win->todos_edit;
        } else {
          target = win->body_edit;
        }
        if (target) {
          const int lines =
              WheelDeltaToScrollLines(GET_WHEEL_DELTA_WPARAM(wparam));
          if (lines != 0) {
            SendMessageW(target, EM_LINESCROLL, 0, static_cast<LPARAM>(lines));
          }
          return 0;
        }
      }
      break;
    }
    case WM_MOUSEMOVE: {
      if (!win->tracking_leave) {
        TRACKMOUSEEVENT tme{sizeof(tme), TME_LEAVE, hwnd, 0};
        if (TrackMouseEvent(&tme)) win->tracking_leave = true;
      }
      POINT pt{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
      std::string next_action;
      std::string next_value;
      for (const auto& btn : win->buttons) {
        if (PtInRect(&btn.rect, pt)) {
          next_action = btn.action;
          next_value = btn.value;
          break;
        }
      }
      if (next_action != win->hovered_action ||
          next_value != win->hovered_value) {
        win->hovered_action = next_action;
        win->hovered_value = next_value;
        InvalidateRect(hwnd, nullptr, FALSE);
      }
      return 0;
    }
    case WM_MOUSELEAVE:
      win->tracking_leave = false;
      if (!win->hovered_action.empty() || !win->hovered_value.empty()) {
        win->hovered_action.clear();
        win->hovered_value.clear();
        InvalidateRect(hwnd, nullptr, FALSE);
      }
      return 0;
    case WM_NCHITTEST: {
      POINT pt{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
      ScreenToClient(hwnd, &pt);
      RECT rc{};
      GetClientRect(hwnd, &rc);
      const float scale = static_cast<float>(GetDpiForWindow(hwnd)) / 96.0f;
      const int border = max(6, static_cast<int>(kBaseResizeBorder * scale));
      const bool left = pt.x < border;
      const bool right = pt.x >= rc.right - border;
      const bool top = pt.y < border;
      const bool bottom = pt.y >= rc.bottom - border;
      if (top && left) return HTTOPLEFT;
      if (top && right) return HTTOPRIGHT;
      if (bottom && left) return HTBOTTOMLEFT;
      if (bottom && right) return HTBOTTOMRIGHT;
      if (left) return HTLEFT;
      if (right) return HTRIGHT;
      if (top) return HTTOP;
      if (bottom) return HTBOTTOM;

      for (const auto& btn : win->buttons) {
        if (PtInRect(&btn.rect, pt)) return HTCLIENT;
      }
      if (win->kind == "editor" && win->preview_mode && pt.y > 58 * scale) {
        // Allow mouse-wheel events anywhere inside preview card body.
        return HTCLIENT;
      }
      if (win->kind == "editor" && !win->preview_mode && win->owner) {
        const int w = static_cast<int>(max(240L, rc.right - rc.left));
        const int h = static_cast<int>(max(240L, rc.bottom - rc.top));
        const int dpi = static_cast<int>(GetDpiForWindow(hwnd));
        const EditorLayout layout = win->owner->ComputeEditorLayout(w, h, dpi);
        if (PtInRect(&layout.body_box, pt) || PtInRect(&layout.todos_box, pt)) {
          return HTCLIENT;
        }
      }
      return HTCAPTION;
    }
    case WM_LBUTTONUP: {
      POINT pt{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
      for (const auto& btn : win->buttons) {
        if (PtInRect(&btn.rect, pt)) {
          if (win->kind == "editor") {
            if (btn.action == "togglePreview" && win->owner) {
              win->owner->ToggleEditorPreview(win);
            } else if (btn.action == "category" && !btn.value.empty()) {
              win->category = btn.value;
              InvalidateRect(hwnd, nullptr, FALSE);
            } else if (win->owner) {
              win->owner->EmitEditorAction(win, btn.action);
            }
          } else if (win->owner) {
            const std::string id = win->id;
            const std::string action = btn.action;
            win->owner->EmitAction(id, action);
          }
          return 0;
        }
      }
      return 0;
    }
    case WM_PAINT:
      if (win->owner) {
        win->owner->PaintWindow(win);
        return 0;
      }
      break;
    case WM_CLOSE:
      if (win->owner) {
        if (win->kind == "editor") {
          win->owner->EmitEditorAction(win, "close");
        } else {
          win->owner->EmitAction(win->id, "dock");
        }
      }
      DestroyWindow(hwnd);
      return 0;
    case WM_NCDESTROY:
      SetWindowLongPtrW(hwnd, GWLP_USERDATA, 0);
      if (win->owner) {
        win->owner->DestroyWindowResources(win);
      }
      win->hwnd = nullptr;
      win->title_edit = nullptr;
      win->body_edit = nullptr;
      win->todos_edit = nullptr;
      return 0;
  }
  return DefWindowProcW(hwnd, message, wparam, lparam);
}
