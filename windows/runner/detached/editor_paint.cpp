#include "../detached_widgets.h"

#include <algorithm>

#include "drawing.h"

using std::max;
using morrow::detached::ArgbToD2D;
using morrow::detached::CreateTextFormat;
using morrow::detached::DrawD2DActionIcon;
using morrow::detached::DrawD2DKindIcon;
using morrow::detached::DrawResizeGrip;
using morrow::detached::LerpD2D;
using morrow::detached::SafeRelease;
using morrow::detached::ScaleRadius;

void DetachedWidgets::PaintEditorContent(ID2D1RenderTarget* rt,
                                         DetachedWindow* win, int w, int h,
                                         float scale) {
  PaintGlassBackdrop(rt, win, w, h, scale);

  const D2D1_COLOR_F surface = ArgbToD2D(win->surface_argb, 1.0f);
  const D2D1_COLOR_F bg = ArgbToD2D(win->bg_argb, 1.0f);
  const D2D1_COLOR_F ink = ArgbToD2D(win->ink_argb, 1.0f);
  const D2D1_COLOR_F muted = ArgbToD2D(win->muted_argb, 1.0f);
  const D2D1_COLOR_F accent = ArgbToD2D(win->accent_argb, 1.0f);
  const D2D1_COLOR_F on_accent = ArgbToD2D(win->on_accent_argb, 1.0f);
  const D2D1_COLOR_F raw_line = ArgbToD2D(win->line_argb);
  const D2D1_COLOR_F line{raw_line.r, raw_line.g, raw_line.b,
                          max(win->dark ? 0.14f : 0.08f, raw_line.a)};

  const float fw = static_cast<float>(w);
  const float pad = 20.0f * scale;
  const float r_pill = ScaleRadius(10.0f, win->corner_radius, scale);
  const float r_box = ScaleRadius(12.0f, win->corner_radius, scale);

  ID2D1SolidColorBrush* ink_b = nullptr;
  ID2D1SolidColorBrush* muted_b = nullptr;
  ID2D1SolidColorBrush* accent_b = nullptr;
  ID2D1SolidColorBrush* on_accent_b = nullptr;
  ID2D1SolidColorBrush* line_b = nullptr;
  ID2D1SolidColorBrush* field_b = nullptr;
  rt->CreateSolidColorBrush(ink, &ink_b);
  rt->CreateSolidColorBrush(muted, &muted_b);
  rt->CreateSolidColorBrush(accent, &accent_b);
  rt->CreateSolidColorBrush(on_accent, &on_accent_b);
  rt->CreateSolidColorBrush(line, &line_b);
  rt->CreateSolidColorBrush(
      LerpD2D(surface, bg, win->dark ? 0.35f : 0.12f, 1.0f), &field_b);

  IDWriteTextFormat* eyebrow_fmt = CreateTextFormat(
      dwrite_factory_, win->font_family, 9.0f * scale, DWRITE_FONT_WEIGHT_NORMAL,
      true);
  IDWriteTextFormat* title_fmt = CreateTextFormat(
      dwrite_factory_, win->font_family, 15.5f * scale,
      DWRITE_FONT_WEIGHT_SEMI_BOLD, true);
  IDWriteTextFormat* label_fmt = CreateTextFormat(
      dwrite_factory_, win->font_family, 11.5f * scale,
      DWRITE_FONT_WEIGHT_SEMI_BOLD, true);
  IDWriteTextFormat* btn_fmt = CreateTextFormat(
      dwrite_factory_, win->font_family, 11.5f * scale,
      DWRITE_FONT_WEIGHT_SEMI_BOLD, true, DWRITE_TEXT_ALIGNMENT_CENTER,
      DWRITE_PARAGRAPH_ALIGNMENT_CENTER);

  // Header icon + eyebrow + title
  const float badge_sz = 34.0f * scale;
  const D2D1_RECT_F badge_rect =
      D2D1::RectF(pad, 14.0f * scale, pad + badge_sz, 14.0f * scale + badge_sz);
  ID2D1SolidColorBrush* badge_bg = nullptr;
  if (SUCCEEDED(rt->CreateSolidColorBrush(
          D2D1::ColorF(accent.r, accent.g, accent.b, 0.14f), &badge_bg)) &&
      badge_bg) {
    const float br = ScaleRadius(11.0f, win->corner_radius, scale);
    rt->FillRoundedRectangle(D2D1::RoundedRect(badge_rect, br, br), badge_bg);
    badge_bg->Release();
  }
  DrawD2DKindIcon(rt, "editor", badge_rect, accent);

  const float title_x = pad + badge_sz + 12.0f * scale;
  const float title_right = fw - pad - 172.0f * scale;
  if (eyebrow_fmt && muted_b) {
    rt->DrawText(L"MORROW / A LITTLE POSSIBILITY", 27, eyebrow_fmt,
                 D2D1::RectF(title_x, 12.5f * scale, max(title_x + 40.0f, title_right),
                             26.5f * scale),
                 muted_b);
  }
  if (title_fmt && ink_b) {
    rt->DrawText(win->title.c_str(), static_cast<UINT32>(win->title.size()),
                 title_fmt,
                 D2D1::RectF(title_x, 26.5f * scale, max(title_x + 40.0f, title_right),
                             51.0f * scale),
                 ink_b);
  }

  win->buttons.clear();
  auto draw_btn = [&](D2D1_RECT_F rect, const wchar_t* label,
                      const std::string& action, const std::string& value,
                      bool primary, bool highlighted) {
    const bool hovered =
        (win->hovered_action == action && win->hovered_value == value);
    if (primary && accent_b) {
      rt->FillRoundedRectangle(D2D1::RoundedRect(rect, r_pill, r_pill), accent_b);
    } else if (highlighted) {
      ID2D1SolidColorBrush* fb = nullptr;
      ID2D1SolidColorBrush* ab = nullptr;
      rt->CreateSolidColorBrush(
          D2D1::ColorF(accent.r, accent.g, accent.b, hovered ? 0.22f : 0.15f), &fb);
      rt->CreateSolidColorBrush(
          D2D1::ColorF(accent.r, accent.g, accent.b, 0.45f), &ab);
      if (fb) {
        rt->FillRoundedRectangle(D2D1::RoundedRect(rect, r_pill, r_pill), fb);
        fb->Release();
      }
      if (ab) {
        rt->DrawRoundedRectangle(D2D1::RoundedRect(rect, r_pill, r_pill), ab,
                                 max(1.0f, 1.0f * scale));
        ab->Release();
      }
    } else {
      const D2D1_COLOR_F f = LerpD2D(surface, bg, hovered ? 0.12f : 0.24f,
                                     hovered ? 0.92f : (win->dark ? 0.55f : 0.76f));
      ID2D1SolidColorBrush* fb = nullptr;
      if (SUCCEEDED(rt->CreateSolidColorBrush(f, &fb)) && fb) {
        rt->FillRoundedRectangle(D2D1::RoundedRect(rect, r_pill, r_pill), fb);
        fb->Release();
      }
      if (line_b) {
        rt->DrawRoundedRectangle(D2D1::RoundedRect(rect, r_pill, r_pill),
                                 line_b, max(1.0f, 1.0f * scale));
      }
    }
    ID2D1SolidColorBrush* tb =
        primary ? on_accent_b : (highlighted ? accent_b : ink_b);
    if (btn_fmt && tb) {
      rt->DrawText(label, static_cast<UINT32>(wcslen(label)), btn_fmt, rect, tb);
    }
    win->buttons.push_back(ActionRect{
        RECT{static_cast<LONG>(rect.left), static_cast<LONG>(rect.top),
             static_cast<LONG>(rect.right), static_cast<LONG>(rect.bottom)},
        action,
        value});
  };
  auto draw_hdr_icon = [&](D2D1_RECT_F rect, const std::string& icon_kind,
                           const std::string& action, bool highlighted,
                           bool filled_icon) {
    const bool hovered = (win->hovered_action == action);
    if (highlighted) {
      ID2D1SolidColorBrush* fb = nullptr;
      ID2D1SolidColorBrush* ab = nullptr;
      rt->CreateSolidColorBrush(
          D2D1::ColorF(accent.r, accent.g, accent.b, hovered ? 0.22f : 0.15f), &fb);
      rt->CreateSolidColorBrush(
          D2D1::ColorF(accent.r, accent.g, accent.b, 0.45f), &ab);
      if (fb) {
        rt->FillRoundedRectangle(D2D1::RoundedRect(rect, r_pill, r_pill), fb);
        fb->Release();
      }
      if (ab) {
        rt->DrawRoundedRectangle(D2D1::RoundedRect(rect, r_pill, r_pill), ab,
                                 max(1.0f, 1.0f * scale));
        ab->Release();
      }
    } else {
      const D2D1_COLOR_F f = LerpD2D(surface, bg, hovered ? 0.12f : 0.24f,
                                     hovered ? 0.92f : (win->dark ? 0.50f : 0.72f));
      ID2D1SolidColorBrush* fb = nullptr;
      if (SUCCEEDED(rt->CreateSolidColorBrush(f, &fb)) && fb) {
        rt->FillRoundedRectangle(D2D1::RoundedRect(rect, r_pill, r_pill), fb);
        fb->Release();
      }
      if (line_b) {
        rt->DrawRoundedRectangle(D2D1::RoundedRect(rect, r_pill, r_pill),
                                 line_b, max(1.0f, 1.0f * scale));
      }
    }
    DrawD2DActionIcon(rt, icon_kind, rect, highlighted ? accent : muted,
                      filled_icon);
    win->buttons.push_back(ActionRect{
        RECT{static_cast<LONG>(rect.left), static_cast<LONG>(rect.top),
             static_cast<LONG>(rect.right), static_cast<LONG>(rect.bottom)},
        action,
        ""});
  };
  auto draw_hdr_mode_pill = [&](D2D1_RECT_F rect, const std::string& icon_kind,
                                const wchar_t* label) {
    const bool hovered = (win->hovered_action == "togglePreview");
    const D2D1_COLOR_F f = LerpD2D(surface, bg, hovered ? 0.12f : 0.24f,
                                   hovered ? 0.92f : (win->dark ? 0.55f : 0.76f));
    ID2D1SolidColorBrush* fb = nullptr;
    if (SUCCEEDED(rt->CreateSolidColorBrush(f, &fb)) && fb) {
      rt->FillRoundedRectangle(D2D1::RoundedRect(rect, r_pill, r_pill), fb);
      fb->Release();
    }
    if (line_b) {
      rt->DrawRoundedRectangle(D2D1::RoundedRect(rect, r_pill, r_pill), line_b,
                               max(1.0f, 1.0f * scale));
    }
    DrawD2DActionIcon(
        rt, icon_kind,
        D2D1::RectF(rect.left + 5.0f * scale, rect.top + 3.0f * scale,
                    rect.left + 23.0f * scale, rect.bottom - 3.0f * scale),
        ink, false);
    if (btn_fmt && ink_b) {
      rt->DrawText(
          label, static_cast<UINT32>(wcslen(label)), btn_fmt,
          D2D1::RectF(rect.left + 20.0f * scale, rect.top, rect.right - 4.0f * scale,
                      rect.bottom),
          ink_b);
    }
    win->buttons.push_back(ActionRect{
        RECT{static_cast<LONG>(rect.left), static_cast<LONG>(rect.top),
             static_cast<LONG>(rect.right), static_cast<LONG>(rect.bottom)},
        "togglePreview",
        ""});
  };

  // Top bar: [Preview pill] [Pin icon] [Dock icon] [Close icon]
  const float top_sz = 28.0f * scale;
  const float top_y = 17.0f * scale;
  const float prev_w = 58.0f * scale;
  const float gap = 6.0f * scale;
  const float close_x = fw - pad - top_sz;
  const float dock_x = close_x - gap - top_sz;
  const float pin_x = dock_x - gap - top_sz;
  const float prev_x = pin_x - gap - prev_w;
  draw_hdr_icon(D2D1::RectF(close_x, top_y, close_x + top_sz, top_y + top_sz),
                "close", "close", false, false);
  draw_hdr_icon(D2D1::RectF(dock_x, top_y, dock_x + top_sz, top_y + top_sz),
                "dock", "dock", false, false);
  draw_hdr_icon(D2D1::RectF(pin_x, top_y, pin_x + top_sz, top_y + top_sz),
                "pin", "togglePin", win->pinned, win->pinned);
  draw_hdr_mode_pill(D2D1::RectF(prev_x, top_y, prev_x + prev_w, top_y + top_sz),
                     "preview", L"预览");

  // Category chips
  struct CatOpt {
    const char* value;
    const wchar_t* label;
  };
  const CatOpt cats[] = {
      {"灵感", L"灵感"},
      {"进行中", L"进行中"},
      {"实验", L"实验"},
  };
  float chip_x = pad;
  const float chip_y = 62.0f * scale;
  const float chip_h = 24.0f * scale;
  for (const auto& c : cats) {
    const float cw = 64.0f * scale;
    draw_btn(D2D1::RectF(chip_x, chip_y, chip_x + cw, chip_y + chip_h), c.label,
             "category", c.value, false, win->category == c.value);
    chip_x += cw + 8.0f * scale;
  }

  // Exact field boxes matching child EDIT HWND geometry
  const int dpi = win->hwnd ? static_cast<int>(GetDpiForWindow(win->hwnd)) : 96;
  const EditorLayout layout = ComputeEditorLayout(w, h, dpi);
  auto to_d2d_rect = [](const RECT& r) {
    return D2D1::RectF(static_cast<float>(r.left), static_cast<float>(r.top),
                       static_cast<float>(r.right), static_cast<float>(r.bottom));
  };
  auto draw_field_box = [&](const RECT& r, bool focused) {
    const D2D1_ROUNDED_RECT rr = D2D1::RoundedRect(to_d2d_rect(r), r_box, r_box);
    if (field_b) rt->FillRoundedRectangle(rr, field_b);
    if (focused) {
      ID2D1SolidColorBrush* focus_b = nullptr;
      if (SUCCEEDED(rt->CreateSolidColorBrush(
              D2D1::ColorF(accent.r, accent.g, accent.b, 0.78f), &focus_b)) &&
          focus_b) {
        rt->DrawRoundedRectangle(rr, focus_b, max(1.6f, 1.6f * scale));
        focus_b->Release();
      }
    } else if (line_b) {
      rt->DrawRoundedRectangle(rr, line_b, max(1.0f, 1.0f * scale));
    }
  };

  draw_field_box(layout.title_box,
                 win->title_edit && win->focused_edit == win->title_edit);
  if (label_fmt && muted_b) {
    const wchar_t* b_lbl = L"正文内容（支持 Markdown）";
    rt->DrawText(b_lbl, static_cast<UINT32>(wcslen(b_lbl)), label_fmt,
                 to_d2d_rect(layout.body_label), muted_b);
  }
  draw_field_box(layout.body_box,
                 win->body_edit && win->focused_edit == win->body_edit);

  if (label_fmt && muted_b) {
    const wchar_t* t_lbl = L"待办清单（每行一条）";
    rt->DrawText(t_lbl, static_cast<UINT32>(wcslen(t_lbl)), label_fmt,
                 to_d2d_rect(layout.todos_label), muted_b);
  }
  draw_field_box(layout.todos_box,
                 win->todos_edit && win->focused_edit == win->todos_edit);

  const float fh = static_cast<float>(h);
  const float btm_h = static_cast<float>(layout.btm_h);
  const float btm_y = static_cast<float>(layout.btm_y);
  if (line_b) {
    rt->DrawLine(D2D1::Point2F(pad, btm_y - 10.0f * scale),
                 D2D1::Point2F(fw - pad, btm_y - 10.0f * scale), line_b,
                 max(1.0f, 1.0f * scale));
  }
  const float save_w = 90.0f * scale;
  const float cancel_w = 72.0f * scale;
  draw_btn(D2D1::RectF(fw - pad - save_w, btm_y, fw - pad, btm_y + btm_h),
           L"保存卡片", "save", "", true, false);
  draw_btn(D2D1::RectF(fw - pad - save_w - 8.0f * scale - cancel_w, btm_y,
                       fw - pad - save_w - 8.0f * scale, btm_y + btm_h),
           L"取消", "close", "", false, false);

  DrawResizeGrip(rt, fw, fh, scale, muted);

  SafeRelease(btn_fmt);
  SafeRelease(label_fmt);
  SafeRelease(title_fmt);
  SafeRelease(eyebrow_fmt);
  SafeRelease(field_b);
  SafeRelease(line_b);
  SafeRelease(on_accent_b);
  SafeRelease(accent_b);
  SafeRelease(muted_b);
  SafeRelease(ink_b);
}
