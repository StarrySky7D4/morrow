#ifndef RUNNER_DETACHED_DRAWING_H_
#define RUNNER_DETACHED_DRAWING_H_

#include <d2d1.h>
#include <dwrite.h>

#include <cstdint>
#include <string>

namespace morrow::detached {

template <typename T>
void SafeRelease(T*& ptr) {
  if (ptr) {
    ptr->Release();
    ptr = nullptr;
  }
}

D2D1_COLOR_F ArgbToD2D(uint32_t argb, float alpha_override = -1.0f);
D2D1_COLOR_F LerpD2D(D2D1_COLOR_F a, D2D1_COLOR_F b, float t,
                     float alpha_override = -1.0f);
COLORREF D2DToColorRef(D2D1_COLOR_F c);
float ScaleRadius(float base, float corner_radius, float scale);
IDWriteTextFormat* CreateTextFormat(IDWriteFactory* factory,
                                    const std::wstring& font_family,
                                    float px_size, DWRITE_FONT_WEIGHT weight,
                                    bool single_line = false,
                                    DWRITE_TEXT_ALIGNMENT align =
                                        DWRITE_TEXT_ALIGNMENT_LEADING,
                                    DWRITE_PARAGRAPH_ALIGNMENT valign =
                                        DWRITE_PARAGRAPH_ALIGNMENT_NEAR);
void DrawD2DKindIcon(ID2D1RenderTarget* rt, const std::string& kind,
                     D2D1_RECT_F box, D2D1_COLOR_F accent);
void DrawD2DActionIcon(ID2D1RenderTarget* rt, const std::string& action,
                       D2D1_RECT_F box, D2D1_COLOR_F color,
                       bool filled = false);
void DrawResizeGrip(ID2D1RenderTarget* rt, float fw, float fh, float scale,
                    D2D1_COLOR_F muted);

}  // namespace morrow::detached

#endif  // RUNNER_DETACHED_DRAWING_H_
