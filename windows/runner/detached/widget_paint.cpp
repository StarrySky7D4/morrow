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

void DetachedWidgets::PaintWindow(DetachedWindow* win) {
  if (!win || !win->hwnd) return;
  PAINTSTRUCT ps{};
  HDC hdc = BeginPaint(win->hwnd, &ps);
  RECT rc{};
  GetClientRect(win->hwnd, &rc);
  const int w = static_cast<int>(max(1L, rc.right - rc.left));
  const int h = static_cast<int>(max(1L, rc.bottom - rc.top));

  HDC mem_dc = CreateCompatibleDC(hdc);
  HBITMAP bmp = CreateCompatibleBitmap(hdc, w, h);
  HGDIOBJ old_bmp = SelectObject(mem_dc, bmp);

  if (EnsureD2DFactories() && SUCCEEDED(dc_target_->BindDC(mem_dc, &rc))) {
    const float scale = static_cast<float>(GetDpiForWindow(win->hwnd)) / 96.0f;
    dc_target_->BeginDraw();
    dc_target_->SetTransform(D2D1::Matrix3x2F::Identity());
    if (win->kind == "editor") {
      if (win->preview_mode) {
        PaintCardPreview(dc_target_, win, w, h, scale);
      } else {
        PaintEditorContent(dc_target_, win, w, h, scale);
      }
    } else {
      PaintWidgetContent(dc_target_, win, w, h, scale);
    }
    const HRESULT hr = dc_target_->EndDraw();
    if (hr == D2DERR_RECREATE_TARGET) {
      SafeRelease(dc_target_);
    }
  }

  BitBlt(hdc, 0, 0, w, h, mem_dc, 0, 0, SRCCOPY);
  SelectObject(mem_dc, old_bmp);
  DeleteObject(bmp);
  DeleteDC(mem_dc);
  EndPaint(win->hwnd, &ps);
}

void DetachedWidgets::PaintGlassBackdrop(ID2D1RenderTarget* rt,
                                           DetachedWindow* win, int w, int h,
                                           float scale) {
  const D2D1_COLOR_F surface = ArgbToD2D(win->surface_argb, 1.0f);
  const D2D1_COLOR_F bg = ArgbToD2D(win->bg_argb, 1.0f);
  const D2D1_COLOR_F accent = ArgbToD2D(win->accent_argb, 1.0f);
  const D2D1_COLOR_F edge = ArgbToD2D(win->edge_argb);

  const float fw = static_cast<float>(w);
  const float fh = static_cast<float>(h);
  const D2D1_RECT_F full = D2D1::RectF(0.0f, 0.0f, fw, fh);

  rt->Clear(LerpD2D(surface, bg, win->dark ? 0.20f : 0.10f, 1.0f));

  // Diagonal Glass linear gradient matching appearance.dart Glass surface
  D2D1_GRADIENT_STOP stops[2] = {
      {0.0f, surface},
      {1.0f, LerpD2D(surface, bg, win->dark ? 0.42f : 0.34f, 1.0f)},
  };
  ID2D1GradientStopCollection* stop_coll = nullptr;
  if (SUCCEEDED(rt->CreateGradientStopCollection(stops, 2, &stop_coll)) &&
      stop_coll) {
    ID2D1LinearGradientBrush* grad = nullptr;
    if (SUCCEEDED(rt->CreateLinearGradientBrush(
            D2D1::LinearGradientBrushProperties(D2D1::Point2F(0.0f, 0.0f),
                                                D2D1::Point2F(fw, fh)),
            stop_coll, &grad)) &&
        grad) {
      rt->FillRectangle(full, grad);
      grad->Release();
    }
    stop_coll->Release();
  }

  // Soft top-left ambient accent glow
  D2D1_GRADIENT_STOP glow_stops[2] = {
      {0.0f, D2D1::ColorF(accent.r, accent.g, accent.b,
                          win->dark ? 0.11f : 0.07f)},
      {1.0f, D2D1::ColorF(accent.r, accent.g, accent.b, 0.0f)},
  };
  ID2D1GradientStopCollection* glow_coll = nullptr;
  if (SUCCEEDED(rt->CreateGradientStopCollection(glow_stops, 2, &glow_coll)) &&
      glow_coll) {
    ID2D1RadialGradientBrush* radial = nullptr;
    if (SUCCEEDED(rt->CreateRadialGradientBrush(
            D2D1::RadialGradientBrushProperties(
                D2D1::Point2F(fw * 0.15f, fh * 0.12f), D2D1::Point2F(0.0f, 0.0f),
                max(160.0f, fw * 0.72f), max(140.0f, fh * 0.68f)),
            glow_coll, &radial)) &&
        radial) {
      rt->FillRectangle(full, radial);
      radial->Release();
    }
    glow_coll->Release();
  }

  // Outer Glass edge + top specular highlight
  const float r = ScaleRadius(14.0f, win->corner_radius, scale);
  const float edge_alpha = max(win->dark ? 0.22f : 0.14f, edge.a);
  ID2D1SolidColorBrush* edge_brush = nullptr;
  if (SUCCEEDED(rt->CreateSolidColorBrush(
          D2D1::ColorF(edge.r, edge.g, edge.b, edge_alpha), &edge_brush)) &&
      edge_brush) {
    rt->DrawRoundedRectangle(
        D2D1::RoundedRect(D2D1::RectF(0.5f, 0.5f, fw - 0.5f, fh - 0.5f), r,
                          r),
        edge_brush, max(1.0f, 1.0f * scale));
    edge_brush->Release();
  }

  ID2D1SolidColorBrush* spec_brush = nullptr;
  if (SUCCEEDED(rt->CreateSolidColorBrush(
          D2D1::ColorF(1.0f, 1.0f, 1.0f, win->dark ? 0.10f : 0.40f),
          &spec_brush)) &&
      spec_brush) {
    rt->DrawLine(D2D1::Point2F(max(10.0f, r), 1.5f * scale),
                 D2D1::Point2F(fw - max(10.0f, r), 1.5f * scale), spec_brush,
                 max(1.0f, 1.0f * scale));
    spec_brush->Release();
  }
}

void DetachedWidgets::PaintWidgetContent(ID2D1RenderTarget* rt,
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
  const float fh = static_cast<float>(h);
  const float pad = 16.0f * scale;
  const float inner_w = max(100.0f, fw - pad * 2.0f);
  const float r_card = ScaleRadius(14.0f, win->corner_radius, scale);
  const float r_pill = ScaleRadius(9.0f, win->corner_radius, scale);

  ID2D1SolidColorBrush* ink_b = nullptr;
  ID2D1SolidColorBrush* muted_b = nullptr;
  ID2D1SolidColorBrush* accent_b = nullptr;
  ID2D1SolidColorBrush* on_accent_b = nullptr;
  ID2D1SolidColorBrush* line_b = nullptr;
  rt->CreateSolidColorBrush(ink, &ink_b);
  rt->CreateSolidColorBrush(muted, &muted_b);
  rt->CreateSolidColorBrush(accent, &accent_b);
  rt->CreateSolidColorBrush(on_accent, &on_accent_b);
  rt->CreateSolidColorBrush(line, &line_b);

  IDWriteTextFormat* eyebrow_fmt = CreateTextFormat(
      dwrite_factory_, win->font_family, 9.0f * scale, DWRITE_FONT_WEIGHT_NORMAL,
      true);
  IDWriteTextFormat* title_fmt = CreateTextFormat(
      dwrite_factory_, win->font_family, 12.5f * scale,
      DWRITE_FONT_WEIGHT_SEMI_BOLD, true);
  IDWriteTextFormat* primary_fmt = CreateTextFormat(
      dwrite_factory_, win->font_family,
      (win->kind == "timer" ? 28.0f : 19.0f) * scale, DWRITE_FONT_WEIGHT_BOLD,
      true);
  IDWriteTextFormat* sec_fmt = CreateTextFormat(
      dwrite_factory_, win->font_family, 11.5f * scale,
      DWRITE_FONT_WEIGHT_NORMAL, true);
  IDWriteTextFormat* btn_fmt = CreateTextFormat(
      dwrite_factory_, win->font_family, 11.0f * scale,
      DWRITE_FONT_WEIGHT_SEMI_BOLD, true, DWRITE_TEXT_ALIGNMENT_CENTER,
      DWRITE_PARAGRAPH_ALIGNMENT_CENTER);

  // Header icon badge + eyebrow + title
  const float badge_sz = 26.0f * scale;
  const D2D1_RECT_F badge_rect =
      D2D1::RectF(pad, pad - 2.0f * scale, pad + badge_sz, pad - 2.0f * scale + badge_sz);
  ID2D1SolidColorBrush* badge_bg = nullptr;
  if (SUCCEEDED(rt->CreateSolidColorBrush(
          D2D1::ColorF(accent.r, accent.g, accent.b, 0.14f), &badge_bg)) &&
      badge_bg) {
    const float br = ScaleRadius(9.0f, win->corner_radius, scale);
    rt->FillRoundedRectangle(D2D1::RoundedRect(badge_rect, br, br), badge_bg);
    badge_bg->Release();
  }
  DrawD2DKindIcon(rt, win->kind, badge_rect, accent);

  const float title_x = pad + badge_sz + 9.0f * scale;
  const float title_right = fw - pad - 64.0f * scale;
  if (eyebrow_fmt && muted_b) {
    rt->DrawText(L"MORROW / STUDIO", 15, eyebrow_fmt,
                 D2D1::RectF(title_x, pad - 3.5f * scale, max(title_x + 40.0f, title_right),
                             pad + 10.5f * scale),
                 muted_b);
  }
  if (title_fmt && ink_b) {
    rt->DrawText(win->title.c_str(), static_cast<UINT32>(win->title.size()),
                 title_fmt,
                 D2D1::RectF(title_x, pad + 8.0f * scale, max(title_x + 40.0f, title_right),
                             pad + 27.0f * scale),
                 ink_b);
  }

  win->buttons.clear();
  const float hdr_btn_sz = 26.0f * scale;
  const float btn_h = 26.0f * scale;
  const D2D1_RECT_F close_rect = D2D1::RectF(
      fw - pad - hdr_btn_sz, pad - 2.0f * scale, fw - pad,
      pad - 2.0f * scale + hdr_btn_sz);
  const D2D1_RECT_F pin_rect = D2D1::RectF(
      close_rect.left - 6.0f * scale - hdr_btn_sz, close_rect.top,
      close_rect.left - 6.0f * scale, close_rect.bottom);

  auto draw_icon_btn = [&](D2D1_RECT_F rect, const std::string& icon_kind,
                           const std::string& action, bool tonal_active,
                           bool filled_icon) {
    const bool hovered = (win->hovered_action == action);
    if (tonal_active) {
      ID2D1SolidColorBrush* fb = nullptr;
      ID2D1SolidColorBrush* ab = nullptr;
      rt->CreateSolidColorBrush(
          D2D1::ColorF(accent.r, accent.g, accent.b, hovered ? 0.22f : 0.14f), &fb);
      rt->CreateSolidColorBrush(
          D2D1::ColorF(accent.r, accent.g, accent.b, 0.42f), &ab);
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
                                     hovered ? 0.90f : (win->dark ? 0.48f : 0.68f));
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
    DrawD2DActionIcon(rt, icon_kind, rect, tonal_active ? accent : muted,
                      filled_icon);
    win->buttons.push_back(ActionRect{
        RECT{static_cast<LONG>(rect.left), static_cast<LONG>(rect.top),
             static_cast<LONG>(rect.right), static_cast<LONG>(rect.bottom)},
        action,
        ""});
  };

  auto draw_pill = [&](D2D1_RECT_F rect, const wchar_t* label,
                       const std::string& action, bool filled_primary,
                       bool tonal_active) {
    const bool hovered = (win->hovered_action == action);
    if (filled_primary && accent_b) {
      rt->FillRoundedRectangle(D2D1::RoundedRect(rect, r_pill, r_pill), accent_b);
    } else if (tonal_active) {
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
      const D2D1_COLOR_F f = LerpD2D(surface, bg, hovered ? 0.12f : 0.26f,
                                     hovered ? 0.92f : (win->dark ? 0.55f : 0.72f));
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
        filled_primary ? on_accent_b : (tonal_active ? accent_b : ink_b);
    if (btn_fmt && tb) {
      rt->DrawText(label, static_cast<UINT32>(wcslen(label)), btn_fmt, rect, tb);
    }
    win->buttons.push_back(ActionRect{
        RECT{static_cast<LONG>(rect.left), static_cast<LONG>(rect.top),
             static_cast<LONG>(rect.right), static_cast<LONG>(rect.bottom)},
        action,
        ""});
  };

  draw_icon_btn(pin_rect, "pin", "togglePin", win->pinned, win->pinned);
  draw_icon_btn(close_rect, "dock", "dock", false, false);

  const float divider_y = pad + badge_sz + 7.0f * scale;
  if (line_b) {
    rt->DrawLine(D2D1::Point2F(pad, divider_y),
                 D2D1::Point2F(fw - pad, divider_y), line_b,
                 max(1.0f, 1.0f * scale));
  }

  // Inner surface container matching WorkbenchTimerCard
  const float footer_reserve = win->kind == "timer" ? (btn_h + 10.0f * scale) : 0.0f;
  const float card_top = divider_y + 10.0f * scale;
  const float card_h = max(68.0f * scale, fh - card_top - pad - footer_reserve);
  const D2D1_RECT_F card_rect =
      D2D1::RectF(pad, card_top, pad + inner_w, card_top + card_h);
  ID2D1SolidColorBrush* card_bg = nullptr;
  if (SUCCEEDED(rt->CreateSolidColorBrush(
          LerpD2D(surface, bg, win->dark ? 0.34f : 0.18f,
                  win->dark ? 0.62f : 0.72f),
          &card_bg)) &&
      card_bg) {
    rt->FillRoundedRectangle(D2D1::RoundedRect(card_rect, r_card, r_card),
                             card_bg);
    card_bg->Release();
  }
  if (line_b) {
    rt->DrawRoundedRectangle(D2D1::RoundedRect(card_rect, r_card, r_card),
                             line_b, max(1.0f, 1.0f * scale));
  }

  const float c_pad = 12.0f * scale;
  if (primary_fmt && ink_b) {
    rt->DrawText(win->primary_text.c_str(),
                 static_cast<UINT32>(win->primary_text.size()), primary_fmt,
                 D2D1::RectF(card_rect.left + c_pad, card_rect.top + 10.0f * scale,
                             card_rect.right - c_pad,
                             card_rect.top + 48.0f * scale),
                 ink_b);
  }
  const std::wstring line2 =
      win->badge_text.empty()
          ? win->secondary_text
          : (win->secondary_text.empty()
                 ? win->badge_text
                 : win->badge_text + L"  ·  " + win->secondary_text);
  if (sec_fmt && muted_b) {
    rt->DrawText(line2.c_str(), static_cast<UINT32>(line2.size()), sec_fmt,
                 D2D1::RectF(card_rect.left + c_pad, card_rect.top + 48.0f * scale,
                             card_rect.right - c_pad,
                             card_rect.top + 68.0f * scale),
                 muted_b);
  }

  if (win->kind == "timer") {
    const D2D1_RECT_F track = D2D1::RectF(
        card_rect.left + c_pad, card_rect.bottom - 12.0f * scale,
        card_rect.right - c_pad, card_rect.bottom - 7.5f * scale);
    if (line_b) {
      rt->FillRoundedRectangle(
          D2D1::RoundedRect(track, 2.2f * scale, 2.2f * scale), line_b);
    }
    const float fill_w =
        max(0.0f, (track.right - track.left) * static_cast<float>(win->progress));
    if (fill_w >= 2.0f && accent_b) {
      rt->FillRoundedRectangle(
          D2D1::RoundedRect(
              D2D1::RectF(track.left, track.top, track.left + fill_w,
                          track.bottom),
              2.2f * scale, 2.2f * scale),
          accent_b);
    }

    const float act_y = fh - pad - btn_h;
    const float toggle_w = 78.0f * scale;
    const float reset_w = 58.0f * scale;
    draw_pill(D2D1::RectF(pad, act_y, pad + toggle_w, act_y + btn_h),
              win->running ? L"暂停" : L"开始", "toggle", !win->running,
              win->running);
    draw_pill(D2D1::RectF(pad + toggle_w + 8.0f * scale, act_y,
                          pad + toggle_w + 8.0f * scale + reset_w, act_y + btn_h),
              L"重置", "reset", false, false);
  }

  DrawResizeGrip(rt, fw, fh, scale, muted);

  SafeRelease(btn_fmt);
  SafeRelease(sec_fmt);
  SafeRelease(primary_fmt);
  SafeRelease(title_fmt);
  SafeRelease(eyebrow_fmt);
  SafeRelease(line_b);
  SafeRelease(on_accent_b);
  SafeRelease(accent_b);
  SafeRelease(muted_b);
  SafeRelease(ink_b);
}
