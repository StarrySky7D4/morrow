#include "drawing.h"

#include <algorithm>

using std::max;
using std::min;

namespace morrow::detached {

D2D1_COLOR_F ArgbToD2D(uint32_t argb, float alpha_override) {
  const float a = alpha_override >= 0.0f
                      ? std::clamp(alpha_override, 0.0f, 1.0f)
                      : static_cast<float>((argb >> 24) & 0xFF) / 255.0f;
  return D2D1::ColorF(static_cast<float>((argb >> 16) & 0xFF) / 255.0f,
                      static_cast<float>((argb >> 8) & 0xFF) / 255.0f,
                      static_cast<float>(argb & 0xFF) / 255.0f, a);
}

D2D1_COLOR_F LerpD2D(D2D1_COLOR_F a, D2D1_COLOR_F b, float t,
                     float alpha_override) {
  const float u = std::clamp(t, 0.0f, 1.0f);
  const float alpha = alpha_override >= 0.0f
                          ? std::clamp(alpha_override, 0.0f, 1.0f)
                          : (a.a + (b.a - a.a) * u);
  return D2D1::ColorF(a.r + (b.r - a.r) * u, a.g + (b.g - a.g) * u,
                      a.b + (b.b - a.b) * u, alpha);
}

COLORREF D2DToColorRef(D2D1_COLOR_F c) {
  return RGB(static_cast<BYTE>(std::clamp(c.r * 255.0f, 0.0f, 255.0f)),
             static_cast<BYTE>(std::clamp(c.g * 255.0f, 0.0f, 255.0f)),
             static_cast<BYTE>(std::clamp(c.b * 255.0f, 0.0f, 255.0f)));
}

float ScaleRadius(float base, float corner_radius, float scale) {
  return base * (std::clamp(corner_radius, 0.0f, 32.0f) / 20.0f) * scale;
}

IDWriteTextFormat* CreateTextFormat(IDWriteFactory* factory,
                                    const std::wstring& font_family,
                                    float px_size, DWRITE_FONT_WEIGHT weight,
                                    bool single_line,
                                    DWRITE_TEXT_ALIGNMENT align,
                                    DWRITE_PARAGRAPH_ALIGNMENT valign) {
  if (!factory) return nullptr;
  IDWriteTextFormat* fmt = nullptr;
  const wchar_t* face =
      font_family.empty() ? L"Microsoft YaHei UI" : font_family.c_str();
  HRESULT hr = factory->CreateTextFormat(
      face, nullptr, weight, DWRITE_FONT_STYLE_NORMAL,
      DWRITE_FONT_STRETCH_NORMAL, max(8.0f, px_size), L"zh-CN", &fmt);
  if (FAILED(hr) || !fmt) {
    hr = factory->CreateTextFormat(
        L"Microsoft YaHei UI", nullptr, weight, DWRITE_FONT_STYLE_NORMAL,
        DWRITE_FONT_STRETCH_NORMAL, max(8.0f, px_size), L"zh-CN", &fmt);
  }
  if (!fmt) return nullptr;
  fmt->SetTextAlignment(align);
  fmt->SetParagraphAlignment(valign);
  if (single_line) {
    fmt->SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP);
    DWRITE_TRIMMING trim{DWRITE_TRIMMING_GRANULARITY_CHARACTER, 0, 0};
    IDWriteInlineObject* ellipsis = nullptr;
    if (SUCCEEDED(factory->CreateEllipsisTrimmingSign(fmt, &ellipsis)) &&
        ellipsis) {
      fmt->SetTrimming(&trim, ellipsis);
      ellipsis->Release();
    }
  } else {
    fmt->SetWordWrapping(DWRITE_WORD_WRAPPING_WRAP);
  }
  return fmt;
}

void DrawD2DKindIcon(ID2D1RenderTarget* rt, const std::string& kind,
                     D2D1_RECT_F box, D2D1_COLOR_F accent) {
  ID2D1SolidColorBrush* brush = nullptr;
  if (FAILED(rt->CreateSolidColorBrush(accent, &brush)) || !brush) return;
  const float stroke = max(1.3f, (box.right - box.left) * 0.085f);
  const float cx = (box.left + box.right) * 0.5f;
  const float cy = (box.top + box.bottom) * 0.5f;
  const float r = (box.right - box.left) * 0.30f;

  if (kind == "timer") {
    rt->DrawEllipse(D2D1::Ellipse(D2D1::Point2F(cx, cy), r, r), brush, stroke);
    rt->DrawLine(D2D1::Point2F(cx, cy), D2D1::Point2F(cx, cy - r * 0.55f),
                 brush, stroke);
    rt->DrawLine(D2D1::Point2F(cx, cy),
                 D2D1::Point2F(cx + r * 0.50f, cy + r * 0.12f), brush, stroke);
  } else if (kind == "schedule") {
    rt->DrawRoundedRectangle(
        D2D1::RoundedRect(
            D2D1::RectF(cx - r, cy - r * 0.85f, cx + r, cy + r), 2.5f, 2.5f),
        brush, stroke);
    rt->DrawLine(D2D1::Point2F(cx - r, cy - r * 0.28f),
                 D2D1::Point2F(cx + r, cy - r * 0.28f), brush, stroke);
    rt->DrawLine(D2D1::Point2F(cx - r * 0.45f, cy - r * 1.1f),
                 D2D1::Point2F(cx - r * 0.45f, cy - r * 0.65f), brush, stroke);
    rt->DrawLine(D2D1::Point2F(cx + r * 0.45f, cy - r * 1.1f),
                 D2D1::Point2F(cx + r * 0.45f, cy - r * 0.65f), brush, stroke);
  } else if (kind == "countdown") {
    rt->DrawLine(D2D1::Point2F(cx - r * 0.7f, cy - r),
                 D2D1::Point2F(cx + r * 0.7f, cy - r), brush, stroke);
    rt->DrawLine(D2D1::Point2F(cx - r * 0.7f, cy + r),
                 D2D1::Point2F(cx + r * 0.7f, cy + r), brush, stroke);
    rt->DrawLine(D2D1::Point2F(cx - r * 0.65f, cy - r),
                 D2D1::Point2F(cx + r * 0.65f, cy + r), brush, stroke);
    rt->DrawLine(D2D1::Point2F(cx + r * 0.65f, cy - r),
                 D2D1::Point2F(cx - r * 0.65f, cy + r), brush, stroke);
  } else if (kind == "automation") {
    const D2D1_POINT_2F p0{cx + r * 0.15f, cy - r};
    const D2D1_POINT_2F p1{cx - r * 0.55f, cy + r * 0.1f};
    const D2D1_POINT_2F p2{cx + r * 0.55f, cy - r * 0.1f};
    const D2D1_POINT_2F p3{cx - r * 0.15f, cy + r};
    rt->DrawLine(p0, p1, brush, stroke);
    rt->DrawLine(p1, p2, brush, stroke);
    rt->DrawLine(p2, p3, brush, stroke);
  } else {
    rt->DrawLine(D2D1::Point2F(cx, cy - r), D2D1::Point2F(cx, cy + r), brush,
                 stroke);
    rt->DrawLine(D2D1::Point2F(cx - r, cy), D2D1::Point2F(cx + r, cy), brush,
                 stroke);
    rt->DrawLine(D2D1::Point2F(cx - r * 0.55f, cy - r * 0.55f),
                 D2D1::Point2F(cx + r * 0.55f, cy + r * 0.55f), brush, stroke);
    rt->DrawLine(D2D1::Point2F(cx + r * 0.55f, cy - r * 0.55f),
                 D2D1::Point2F(cx - r * 0.55f, cy + r * 0.55f), brush, stroke);
  }
  brush->Release();
}

void DrawD2DActionIcon(ID2D1RenderTarget* rt, const std::string& action,
                       D2D1_RECT_F box, D2D1_COLOR_F color,
                       bool filled) {
  ID2D1SolidColorBrush* brush = nullptr;
  if (FAILED(rt->CreateSolidColorBrush(color, &brush)) || !brush) return;
  const float w = box.right - box.left;
  const float h = box.bottom - box.top;
  const float stroke = max(1.35f, min(w, h) * 0.062f);
  const float cx = (box.left + box.right) * 0.5f;
  const float cy = (box.top + box.bottom) * 0.5f;
  const float r = min(w, h) * 0.25f;

  if (action == "close") {
    rt->DrawLine(D2D1::Point2F(cx - r * 0.72f, cy - r * 0.72f),
                 D2D1::Point2F(cx + r * 0.72f, cy + r * 0.72f), brush, stroke);
    rt->DrawLine(D2D1::Point2F(cx + r * 0.72f, cy - r * 0.72f),
                 D2D1::Point2F(cx - r * 0.72f, cy + r * 0.72f), brush, stroke);
  } else if (action == "pin") {
    const D2D1_RECT_F head =
        D2D1::RectF(cx - r * 0.52f, cy - r * 0.85f, cx + r * 0.52f,
                    cy - r * 0.12f);
    if (filled) {
      rt->FillRoundedRectangle(D2D1::RoundedRect(head, stroke, stroke), brush);
    } else {
      rt->DrawRoundedRectangle(D2D1::RoundedRect(head, stroke, stroke), brush,
                               stroke);
    }
    rt->DrawLine(D2D1::Point2F(cx - r * 0.72f, cy - r * 0.10f),
                 D2D1::Point2F(cx + r * 0.72f, cy - r * 0.10f), brush, stroke);
    rt->DrawLine(D2D1::Point2F(cx, cy - r * 0.10f),
                 D2D1::Point2F(cx, cy + r * 0.85f), brush, stroke);
  } else if (action == "dock") {
    rt->DrawRoundedRectangle(
        D2D1::RoundedRect(
            D2D1::RectF(cx - r * 0.80f, cy - r * 0.75f, cx + r * 0.80f,
                        cy + r * 0.75f),
            stroke * 1.3f, stroke * 1.3f),
        brush, stroke);
    rt->DrawLine(D2D1::Point2F(cx - r * 0.30f, cy),
                 D2D1::Point2F(cx + r * 0.48f, cy), brush, stroke);
    rt->DrawLine(D2D1::Point2F(cx - r * 0.30f, cy),
                 D2D1::Point2F(cx + r * 0.08f, cy - r * 0.35f), brush, stroke);
    rt->DrawLine(D2D1::Point2F(cx - r * 0.30f, cy),
                 D2D1::Point2F(cx + r * 0.08f, cy + r * 0.35f), brush, stroke);
  } else if (action == "edit") {
    rt->DrawLine(D2D1::Point2F(cx - r * 0.55f, cy + r * 0.55f),
                 D2D1::Point2F(cx + r * 0.55f, cy - r * 0.55f), brush,
                 stroke * 1.15f);
    rt->DrawLine(D2D1::Point2F(cx - r * 0.75f, cy + r * 0.75f),
                 D2D1::Point2F(cx - r * 0.25f, cy + r * 0.68f), brush, stroke);
    rt->DrawLine(D2D1::Point2F(cx - r * 0.75f, cy + r * 0.75f),
                 D2D1::Point2F(cx - r * 0.68f, cy + r * 0.25f), brush, stroke);
  } else if (action == "preview") {
    rt->DrawEllipse(D2D1::Ellipse(D2D1::Point2F(cx, cy), r * 0.90f, r * 0.52f),
                    brush, stroke);
    rt->FillEllipse(D2D1::Ellipse(D2D1::Point2F(cx, cy), r * 0.28f, r * 0.28f),
                    brush);
  }
  brush->Release();
}

void DrawResizeGrip(ID2D1RenderTarget* rt, float fw, float fh, float scale,
                    D2D1_COLOR_F muted) {
  ID2D1SolidColorBrush* grip_b = nullptr;
  if (FAILED(rt->CreateSolidColorBrush(
          D2D1::ColorF(muted.r, muted.g, muted.b, 0.38f), &grip_b)) ||
      !grip_b) {
    return;
  }
  const float stroke = max(1.1f, 1.1f * scale);
  rt->DrawLine(D2D1::Point2F(fw - 13.0f * scale, fh - 5.0f * scale),
               D2D1::Point2F(fw - 5.0f * scale, fh - 13.0f * scale), grip_b,
               stroke);
  rt->DrawLine(D2D1::Point2F(fw - 9.0f * scale, fh - 5.0f * scale),
               D2D1::Point2F(fw - 5.0f * scale, fh - 9.0f * scale), grip_b,
               stroke);
  grip_b->Release();
}

}  // namespace morrow::detached
