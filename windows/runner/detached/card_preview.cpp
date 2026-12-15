#include "../detached_widgets.h"

#include <algorithm>

#include "drawing.h"
#include "text.h"

using std::max;
using morrow::detached::ArgbToD2D;
using morrow::detached::CreateTextFormat;
using morrow::detached::DrawD2DActionIcon;
using morrow::detached::DrawD2DKindIcon;
using morrow::detached::DrawResizeGrip;
using morrow::detached::LerpD2D;
using morrow::detached::SafeRelease;
using morrow::detached::ScaleRadius;
using morrow::detached::Utf8ToWide;

namespace {

std::vector<std::wstring> SplitLines(const std::wstring& text) {
  std::vector<std::wstring> out;
  size_t start = 0;
  while (start <= text.size()) {
    const size_t pos = text.find(L'\n', start);
    if (pos == std::wstring::npos) {
      out.push_back(text.substr(start));
      break;
    }
    out.push_back(text.substr(start, pos - start));
    start = pos + 1;
  }
  return out;
}

}  // namespace

void DetachedWidgets::PaintCardPreview(ID2D1RenderTarget* rt,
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
  const float pad = 22.0f * scale;
  const float inner_w = max(120.0f, fw - pad * 2.0f);
  const float r_pill = ScaleRadius(10.0f, win->corner_radius, scale);
  const float r_card = ScaleRadius(16.0f, win->corner_radius, scale);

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
  IDWriteTextFormat* hdr_fmt = CreateTextFormat(
      dwrite_factory_, win->font_family, 15.5f * scale,
      DWRITE_FONT_WEIGHT_SEMI_BOLD, true);
  IDWriteTextFormat* card_title_fmt = CreateTextFormat(
      dwrite_factory_, win->font_family, 20.0f * scale,
      DWRITE_FONT_WEIGHT_BOLD, false);
  IDWriteTextFormat* h2_fmt = CreateTextFormat(
      dwrite_factory_, win->font_family, 15.0f * scale,
      DWRITE_FONT_WEIGHT_BOLD, false);
  IDWriteTextFormat* body_fmt = CreateTextFormat(
      dwrite_factory_, win->font_family, 13.5f * scale,
      DWRITE_FONT_WEIGHT_NORMAL, false);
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
  const std::wstring preview_hdr =
      win->card_title.empty() ? win->title : win->card_title;
  if (hdr_fmt && ink_b) {
    rt->DrawText(preview_hdr.c_str(), static_cast<UINT32>(preview_hdr.size()),
                 hdr_fmt,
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
    DrawD2DActionIcon(
        rt, icon_kind,
        D2D1::RectF(rect.left + 5.0f * scale, rect.top + 3.0f * scale,
                    rect.left + 23.0f * scale, rect.bottom - 3.0f * scale),
        accent, false);
    if (btn_fmt && accent_b) {
      rt->DrawText(
          label, static_cast<UINT32>(wcslen(label)), btn_fmt,
          D2D1::RectF(rect.left + 20.0f * scale, rect.top, rect.right - 4.0f * scale,
                      rect.bottom),
          accent_b);
    }
    win->buttons.push_back(ActionRect{
        RECT{static_cast<LONG>(rect.left), static_cast<LONG>(rect.top),
             static_cast<LONG>(rect.right), static_cast<LONG>(rect.bottom)},
        "togglePreview",
        ""});
  };

  // Top bar: [Edit pill] [Pin icon] [Dock icon] [Close icon]
  const float top_sz = 28.0f * scale;
  const float top_y = 17.0f * scale;
  const float edit_w = 58.0f * scale;
  const float gap = 6.0f * scale;
  const float close_x = fw - pad - top_sz;
  const float dock_x = close_x - gap - top_sz;
  const float pin_x = dock_x - gap - top_sz;
  const float edit_x = pin_x - gap - edit_w;
  draw_hdr_icon(D2D1::RectF(close_x, top_y, close_x + top_sz, top_y + top_sz),
                "close", "close", false, false);
  draw_hdr_icon(D2D1::RectF(dock_x, top_y, dock_x + top_sz, top_y + top_sz),
                "dock", "dock", false, false);
  draw_hdr_icon(D2D1::RectF(pin_x, top_y, pin_x + top_sz, top_y + top_sz),
                "pin", "togglePin", win->pinned, win->pinned);
  draw_hdr_mode_pill(D2D1::RectF(edit_x, top_y, edit_x + edit_w, top_y + top_sz),
                     "edit", L"编辑");

  const float hdr_div_y = 58.0f * scale;
  if (line_b) {
    rt->DrawLine(D2D1::Point2F(pad, hdr_div_y),
                 D2D1::Point2F(fw - pad, hdr_div_y), line_b,
                 max(1.0f, 1.0f * scale));
  }

  // Preview card container (scrollable via mouse wheel with ZERO scrollbar!)
  const float btm_h = 30.0f * scale;
  const float btm_y = fh - pad - btm_h;
  const float card_top = hdr_div_y + 12.0f * scale;
  const float card_bot = btm_y - 16.0f * scale;
  const D2D1_RECT_F card_rect = D2D1::RectF(pad, card_top, pad + inner_w, card_bot);

  ID2D1SolidColorBrush* card_bg = nullptr;
  if (SUCCEEDED(rt->CreateSolidColorBrush(
          LerpD2D(surface, bg, win->dark ? 0.30f : 0.14f,
                  win->dark ? 0.65f : 0.78f),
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

  // Clipped scrollable preview content
  const D2D1_RECT_F clip_rect = D2D1::RectF(
      card_rect.left + 1.0f, card_rect.top + 8.0f * scale,
      card_rect.right - 1.0f, card_rect.bottom - 8.0f * scale);
  rt->PushAxisAlignedClip(clip_rect, D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);

  const float cp = 18.0f * scale;
  const float text_x = card_rect.left + cp;
  const float text_w = max(80.0f, (card_rect.right - card_rect.left) - cp * 2.0f);
  float cur_y = card_rect.top + 16.0f * scale - win->preview_scroll;
  const float start_content_y = card_rect.top + 16.0f * scale;

  // Category tag
  const std::wstring cat_w = Utf8ToWide(win->category);
  const float cat_w_px = max(48.0f, static_cast<float>(cat_w.size()) * 14.0f) * scale;
  const D2D1_RECT_F cat_rect =
      D2D1::RectF(text_x, cur_y, text_x + cat_w_px, cur_y + 20.0f * scale);
  ID2D1SolidColorBrush* cat_bg = nullptr;
  if (SUCCEEDED(rt->CreateSolidColorBrush(
          D2D1::ColorF(accent.r, accent.g, accent.b, 0.14f), &cat_bg)) &&
      cat_bg) {
    rt->FillRoundedRectangle(
        D2D1::RoundedRect(cat_rect, 6.0f * scale, 6.0f * scale), cat_bg);
    cat_bg->Release();
  }
  if (btn_fmt && accent_b) {
    rt->DrawText(cat_w.c_str(), static_cast<UINT32>(cat_w.size()), btn_fmt,
                 cat_rect, accent_b);
  }
  cur_y += 28.0f * scale;

  auto draw_wrapped = [&](const std::wstring& txt, IDWriteTextFormat* fmt,
                          ID2D1SolidColorBrush* br, float x_off, float gap_after) {
    if (txt.empty() || !fmt || !br) {
      cur_y += 10.0f * scale;
      return;
    }
    IDWriteTextLayout* layout = nullptr;
    const float avail_w = max(40.0f, text_w - x_off);
    if (SUCCEEDED(dwrite_factory_->CreateTextLayout(
            txt.c_str(), static_cast<UINT32>(txt.size()), fmt, avail_w, 4096.0f,
            &layout)) &&
        layout) {
      DWRITE_TEXT_METRICS tm{};
      layout->GetMetrics(&tm);
      rt->DrawTextLayout(D2D1::Point2F(text_x + x_off, cur_y), layout, br);
      cur_y += tm.height + gap_after;
      layout->Release();
    }
  };

  draw_wrapped(win->card_title, card_title_fmt, ink_b, 0.0f, 12.0f * scale);

  const std::vector<std::wstring> lines = SplitLines(win->card_body);
  for (const auto& raw_line_txt : lines) {
    if (raw_line_txt.empty()) {
      cur_y += 8.0f * scale;
      continue;
    }
    if (raw_line_txt.rfind(L"# ", 0) == 0 || raw_line_txt.rfind(L"## ", 0) == 0) {
      const size_t strip = raw_line_txt.find(L' ') + 1;
      draw_wrapped(raw_line_txt.substr(strip), h2_fmt, ink_b, 0.0f, 6.0f * scale);
    } else if (raw_line_txt.rfind(L"- ", 0) == 0 ||
               raw_line_txt.rfind(L"* ", 0) == 0) {
      if (accent_b) {
        rt->FillEllipse(
            D2D1::Ellipse(D2D1::Point2F(text_x + 5.0f * scale, cur_y + 9.0f * scale),
                          2.5f * scale, 2.5f * scale),
            accent_b);
      }
      draw_wrapped(raw_line_txt.substr(2), body_fmt, ink_b, 14.0f * scale,
                   5.0f * scale);
    } else {
      draw_wrapped(raw_line_txt, body_fmt, ink_b, 0.0f, 6.0f * scale);
    }
  }

  const std::vector<std::wstring> todos = SplitLines(win->card_todos);
  bool has_todos = false;
  for (const auto& td : todos) {
    if (!td.empty()) {
      has_todos = true;
      break;
    }
  }
  if (has_todos) {
    cur_y += 8.0f * scale;
    if (line_b) {
      rt->DrawLine(D2D1::Point2F(text_x, cur_y),
                   D2D1::Point2F(text_x + text_w, cur_y), line_b,
                   max(1.0f, 1.0f * scale));
    }
    cur_y += 10.0f * scale;
    draw_wrapped(L"待办清单", label_fmt, accent_b, 0.0f, 6.0f * scale);
    for (const auto& td : todos) {
      if (td.empty()) continue;
      if (accent_b) {
        rt->DrawRoundedRectangle(
            D2D1::RoundedRect(
                D2D1::RectF(text_x + 1.0f * scale, cur_y + 4.0f * scale,
                            text_x + 11.0f * scale, cur_y + 14.0f * scale),
                2.5f * scale, 2.5f * scale),
            accent_b, max(1.1f, 1.1f * scale));
      }
      draw_wrapped(td, body_fmt, ink_b, 18.0f * scale, 6.0f * scale);
    }
  }

  const float total_h = (cur_y + win->preview_scroll) - start_content_y;
  const float view_h = max(40.0f, card_bot - start_content_y - 12.0f * scale);
  win->preview_max_scroll = max(0.0f, total_h - view_h);
  if (win->preview_scroll > win->preview_max_scroll) {
    win->preview_scroll = win->preview_max_scroll;
  }

  // Subtle edge fades inside clip_rect to cue scrollability without any right-side scrollbar.
  const D2D1_COLOR_F card_fade =
      LerpD2D(surface, bg, win->dark ? 0.30f : 0.14f, 0.96f);
  const D2D1_COLOR_F card_fade_zero{card_fade.r, card_fade.g, card_fade.b, 0.0f};
  auto draw_fade = [&](float y0, float y1, D2D1_COLOR_F c0, D2D1_COLOR_F c1) {
    D2D1_GRADIENT_STOP stops[2] = {{0.0f, c0}, {1.0f, c1}};
    ID2D1GradientStopCollection* coll = nullptr;
    if (SUCCEEDED(rt->CreateGradientStopCollection(stops, 2, &coll)) && coll) {
      ID2D1LinearGradientBrush* grad = nullptr;
      if (SUCCEEDED(rt->CreateLinearGradientBrush(
              D2D1::LinearGradientBrushProperties(D2D1::Point2F(0.0f, y0),
                                                  D2D1::Point2F(0.0f, y1)),
              coll, &grad)) &&
          grad) {
        rt->FillRectangle(
            D2D1::RectF(clip_rect.left, y0, clip_rect.right, y1), grad);
        grad->Release();
      }
      coll->Release();
    }
  };
  if (win->preview_scroll > 2.0f) {
    draw_fade(clip_rect.top, clip_rect.top + 16.0f * scale, card_fade,
              card_fade_zero);
  }
  if (win->preview_scroll < win->preview_max_scroll - 2.0f) {
    draw_fade(clip_rect.bottom - 22.0f * scale, clip_rect.bottom,
              card_fade_zero, card_fade);
  }

  rt->PopAxisAlignedClip();

  // Footer divider + actions
  if (line_b) {
    rt->DrawLine(D2D1::Point2F(pad, btm_y - 10.0f * scale),
                 D2D1::Point2F(fw - pad, btm_y - 10.0f * scale), line_b,
                 max(1.0f, 1.0f * scale));
  }
  const float edit_btn_w = 92.0f * scale;
  const float back_btn_w = 96.0f * scale;
  draw_btn(D2D1::RectF(fw - pad - edit_btn_w, btm_y, fw - pad, btm_y + btm_h),
           L"编辑卡片", "togglePreview", "", true, false);
  draw_btn(D2D1::RectF(fw - pad - edit_btn_w - 8.0f * scale - back_btn_w, btm_y,
                       fw - pad - edit_btn_w - 8.0f * scale, btm_y + btm_h),
           L"回到主窗体", "dock", "", false, false);

  DrawResizeGrip(rt, fw, fh, scale, muted);

  SafeRelease(btn_fmt);
  SafeRelease(label_fmt);
  SafeRelease(body_fmt);
  SafeRelease(h2_fmt);
  SafeRelease(card_title_fmt);
  SafeRelease(hdr_fmt);
  SafeRelease(eyebrow_fmt);
  SafeRelease(line_b);
  SafeRelease(on_accent_b);
  SafeRelease(accent_b);
  SafeRelease(muted_b);
  SafeRelease(ink_b);
}
