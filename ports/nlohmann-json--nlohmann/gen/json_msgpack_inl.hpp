#pragma once
// nlohmann-json atom extraction: out-of-class template definitions (binary-msgpack)
// generated from the sha256-verified upstream source; do not edit

#include <nlohmann/json.hpp>

NLOHMANN_JSON_NAMESPACE_BEGIN

NLOHMANN_BASIC_JSON_TPL_DECLARATION
inline std::vector<std::uint8_t> NLOHMANN_BASIC_JSON_TPL::to_msgpack(const basic_json& j)
{
        std::vector<std::uint8_t> result;
        to_msgpack(j, result);
        return result;
    }

NLOHMANN_BASIC_JSON_TPL_DECLARATION
inline void NLOHMANN_BASIC_JSON_TPL::to_msgpack(const basic_json& j, detail::output_adapter<std::uint8_t> o)
{
        binary_writer<std::uint8_t>(o).write_msgpack(j);
    }

NLOHMANN_BASIC_JSON_TPL_DECLARATION
inline void NLOHMANN_BASIC_JSON_TPL::to_msgpack(const basic_json& j, detail::output_adapter<char> o)
{
        binary_writer<char>(o).write_msgpack(j);
    }

NLOHMANN_BASIC_JSON_TPL_DECLARATION
template<typename InputType>
inline NLOHMANN_BASIC_JSON_TPL NLOHMANN_BASIC_JSON_TPL::from_msgpack(InputType&& i, const bool strict, const bool allow_exceptions)
{
        basic_json result;
        auto ia = detail::input_adapter(std::forward<InputType>(i));
        detail::json_sax_dom_parser<basic_json, decltype(ia)> sdp(result, allow_exceptions);
        const bool res = binary_reader<decltype(ia)>(std::move(ia), input_format_t::msgpack).sax_parse(input_format_t::msgpack, &sdp, strict); // cppcheck-suppress[accessMoved]
        return res ? result : basic_json(value_t::discarded);
    }

NLOHMANN_BASIC_JSON_TPL_DECLARATION
template<typename IteratorType>
inline NLOHMANN_BASIC_JSON_TPL NLOHMANN_BASIC_JSON_TPL::from_msgpack(IteratorType first, IteratorType last, const bool strict, const bool allow_exceptions)
{
        basic_json result;
        auto ia = detail::input_adapter(std::move(first), std::move(last));
        detail::json_sax_dom_parser<basic_json, decltype(ia)> sdp(result, allow_exceptions);
        const bool res = binary_reader<decltype(ia)>(std::move(ia), input_format_t::msgpack).sax_parse(input_format_t::msgpack, &sdp, strict); // cppcheck-suppress[accessMoved]
        return res ? result : basic_json(value_t::discarded);
    }

NLOHMANN_BASIC_JSON_TPL_DECLARATION
template<typename T>
inline NLOHMANN_BASIC_JSON_TPL NLOHMANN_BASIC_JSON_TPL::from_msgpack(const T* ptr, std::size_t len, const bool strict, const bool allow_exceptions)
{
        return from_msgpack(ptr, ptr + len, strict, allow_exceptions);
    }

NLOHMANN_BASIC_JSON_TPL_DECLARATION
inline NLOHMANN_BASIC_JSON_TPL NLOHMANN_BASIC_JSON_TPL::from_msgpack(detail::span_input_adapter&& i, const bool strict, const bool allow_exceptions)
{
        basic_json result;
        auto ia = i.get();
        detail::json_sax_dom_parser<basic_json, decltype(ia)> sdp(result, allow_exceptions);
        // NOLINTNEXTLINE(hicpp-move-const-arg,performance-move-const-arg)
        const bool res = binary_reader<decltype(ia)>(std::move(ia), input_format_t::msgpack).sax_parse(input_format_t::msgpack, &sdp, strict); // cppcheck-suppress[accessMoved]
        return res ? result : basic_json(value_t::discarded);
    }

NLOHMANN_JSON_NAMESPACE_END
