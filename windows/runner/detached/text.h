#ifndef RUNNER_DETACHED_TEXT_H_
#define RUNNER_DETACHED_TEXT_H_

#include <string>

namespace morrow::detached {

std::wstring Utf8ToWide(const std::string& utf8);
std::string WideToUtf8(const std::wstring& wide);
std::wstring NormalizeToCrLf(const std::wstring& text);
std::wstring NormalizeToLf(const std::wstring& text);

}  // namespace morrow::detached

#endif  // RUNNER_DETACHED_TEXT_H_
