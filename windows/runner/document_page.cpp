#include <fcntl.h>
#include <io.h>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <iostream>
#include <limits>
#include <string>
#include <vector>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Data.Pdf.h>
#include <winrt/Windows.Graphics.Imaging.h>
#include <winrt/Windows.Media.Ocr.h>
#include <winrt/Windows.Storage.h>
#include <winrt/Windows.Storage.Streams.h>

using namespace winrt::Windows;
using namespace Storage::Streams;
using namespace Graphics::Imaging;

// One local PDF page, returned as page count, UTF-8 text length, text and PNG.
// The caller supplies the already-resolved attachment and never passes a model path.
int wmain(int argc, wchar_t* argv[]) {
  if (argc != 3) return 1;
  try {
    winrt::init_apartment(winrt::apartment_type::multi_threaded);
    const auto file = Storage::StorageFile::GetFileFromPathAsync(argv[1]).get();
    const auto pdf = Data::Pdf::PdfDocument::LoadFromFileAsync(file).get();
    const auto index = std::stoul(argv[2]);
    if (index >= pdf.PageCount()) return 2;
    auto page = pdf.GetPage(index);
    const auto size = page.Size();
    if (!(size.Width > 0 && size.Height > 0)) return 2;
    const double scale = 1600.0 / std::max(size.Width, size.Height);
    Data::Pdf::PdfPageRenderOptions render;
    render.DestinationWidth(static_cast<uint32_t>(std::max(1.0, std::round(size.Width * scale))));
    render.DestinationHeight(static_cast<uint32_t>(std::max(1.0, std::round(size.Height * scale))));
    render.BitmapEncoderId(BitmapEncoder::PngEncoderId());
    InMemoryRandomAccessStream stream;
    page.RenderToStreamAsync(stream, render).get();
    page.Close();
    if (stream.Size() == 0 || stream.Size() > 16 * 1024 * 1024) return 2;
    std::string text;
    try {
      stream.Seek(0);
      const auto engine = Media::Ocr::OcrEngine::TryCreateFromUserProfileLanguages();
      if (engine) {
        const auto decoder = BitmapDecoder::CreateAsync(stream).get();
        const auto bitmap = decoder.GetSoftwareBitmapAsync(BitmapPixelFormat::Bgra8,
            BitmapAlphaMode::Ignore).get();
        const auto result = engine.RecognizeAsync(bitmap).get();
        for (const auto& line : result.Lines()) {
          text += winrt::to_string(line.Text()) + "\n";
        }
      }
    } catch (const winrt::hresult_error&) {
      // The rendered page is also available when a language pack is absent.
    }
    const auto count = static_cast<uint32_t>(stream.Size());
    auto reader = DataReader(stream.GetInputStreamAt(0));
    if (reader.LoadAsync(count).get() != count) return 2;
    std::vector<uint8_t> pixels(count);
    reader.ReadBytes(pixels);
    _setmode(_fileno(stdout), _O_BINARY);
    std::cout << pdf.PageCount() << '\n' << text.size() << '\n' << text;
    std::cout.write(reinterpret_cast<const char*>(pixels.data()), pixels.size());
    std::cout.flush();
    return std::cout ? 0 : 2;
  } catch (...) {
    return 2;
  }
}
