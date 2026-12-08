// The checked translation unit of the Safe C++ build: compiled with -fsafe-cxx, it holds the only copy of
// cxxopts.hpp's out-of-class definitions (plain files define CXXOPTS_DECLARATIONS_ONLY and link against it),
// and instantiates the value templates for the types upstream's tests use, so their bodies are checked too.
#define CXXOPTS_COMPILED
#include "cxxopts.hpp"

#include <cstdint>
#include <filesystem>
#include <optional>
#include <string>
#include <vector>

namespace cxxopts {
namespace values {
template class standard_value<int>;
template class standard_value<unsigned>;
template class standard_value<long>;
template class standard_value<long long>;
template class standard_value<std::int8_t>;
template class standard_value<std::uint8_t>;
template class standard_value<std::int16_t>;
template class standard_value<std::uint16_t>;
template class standard_value<std::uint64_t>;
template class standard_value<char>;
template class standard_value<float>;
template class standard_value<double>;
template class standard_value<long double>;
template class standard_value<std::string>;
template class standard_value<std::filesystem::path>;
template class standard_value<std::optional<bool>>;
template class standard_value<std::optional<int>>;
template class standard_value<std::vector<std::string>>;
template class standard_value<std::vector<int>>;
template class standard_value<std::vector<unsigned>>;
template class standard_value<std::vector<std::int8_t>>;
template class standard_value<std::vector<float>>;
template class standard_value<std::vector<double>>;
} // namespace values

template std::shared_ptr<Value> value<int>();
template std::shared_ptr<Value> value<bool>();
template std::shared_ptr<Value> value<std::string>();
template std::shared_ptr<Value> value<std::vector<std::string>>();

template const int &OptionValue::as<int>() const;
template const bool &OptionValue::as<bool>() const;
template const std::string &OptionValue::as<std::string>() const;
template const std::vector<std::string> &OptionValue::as<std::vector<std::string>>() const;
template int KeyValue::as<int>() const;
template std::optional<int> OptionValue::as_optional<int>() const;
template std::optional<int> ParseResult::as_optional<int>(const std::string &) const;
} // namespace cxxopts
