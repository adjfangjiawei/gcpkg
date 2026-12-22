#pragma once
// nlohmann-json atom extraction: out-of-class template definitions (binary-cbor)
// generated from the sha256-verified upstream source; do not edit

#include <nlohmann/json.hpp>

NLOHMANN_JSON_NAMESPACE_BEGIN

NLOHMANN_BASIC_JSON_TPL_DECLARATION
inline std::vector<std::uint8_t> NLOHMANN_BASIC_JSON_TPL::to_cbor(const basic_json& j)
{
        std::vector<std::uint8_t> result;
        to_cbor(j, result);
        return result;
    }

NLOHMANN_BASIC_JSON_TPL_DECLARATION
inline void NLOHMANN_BASIC_JSON_TPL::to_cbor(const basic_json& j, detail::output_adapter<std::uint8_t> o)
{
        binary_writer<std::uint8_t>(o).write_cbor(j);
    }

NLOHMANN_BASIC_JSON_TPL_DECLARATION
inline void NLOHMANN_BASIC_JSON_TPL::to_cbor(const basic_json& j, detail::output_adapter<char> o)
{
        binary_writer<char>(o).write_cbor(j);
    }

NLOHMANN_BASIC_JSON_TPL_DECLARATION
template<typename InputType>
inline NLOHMANN_BASIC_JSON_TPL NLOHMANN_BASIC_JSON_TPL::from_cbor(InputType&& i, const bool strict, const bool allow_exceptions, const cbor_tag_handler_t tag_handler)
{
        basic_json result;
        auto ia = detail::input_adapter(std::forward<InputType>(i));
        detail::json_sax_dom_parser<basic_json, decltype(ia)> sdp(result, allow_exceptions);
        const bool res = binary_reader<decltype(ia)>(std::move(ia), input_format_t::cbor).sax_parse(input_format_t::cbor, &sdp, strict, tag_handler); // cppcheck-suppress[accessMoved]
        return res ? result : basic_json(value_t::discarded);
    }

NLOHMANN_BASIC_JSON_TPL_DECLARATION
template<typename IteratorType>
inline NLOHMANN_BASIC_JSON_TPL NLOHMANN_BASIC_JSON_TPL::from_cbor(IteratorType first, IteratorType last, const bool strict, const bool allow_exceptions, const cbor_tag_handler_t tag_handler)
{
        basic_json result;
        auto ia = detail::input_adapter(std::move(first), std::move(last));
        detail::json_sax_dom_parser<basic_json, decltype(ia)> sdp(result, allow_exceptions);
        const bool res = binary_reader<decltype(ia)>(std::move(ia), input_format_t::cbor).sax_parse(input_format_t::cbor, &sdp, strict, tag_handler); // cppcheck-suppress[accessMoved]
        return res ? result : basic_json(value_t::discarded);
    }

NLOHMANN_BASIC_JSON_TPL_DECLARATION
template<typename T>
inline NLOHMANN_BASIC_JSON_TPL NLOHMANN_BASIC_JSON_TPL::from_cbor(const T* ptr, std::size_t len, const bool strict, const bool allow_exceptions, const cbor_tag_handler_t tag_handler)
{
        return from_cbor(ptr, ptr + len, strict, allow_exceptions, tag_handler);
    }

NLOHMANN_BASIC_JSON_TPL_DECLARATION
inline NLOHMANN_BASIC_JSON_TPL NLOHMANN_BASIC_JSON_TPL::from_cbor(detail::span_input_adapter&& i, const bool strict, const bool allow_exceptions, const cbor_tag_handler_t tag_handler)
{
        basic_json result;
        auto ia = i.get();
        detail::json_sax_dom_parser<basic_json, decltype(ia)> sdp(result, allow_exceptions);
        // NOLINTNEXTLINE(hicpp-move-const-arg,performance-move-const-arg)
        const bool res = binary_reader<decltype(ia)>(std::move(ia), input_format_t::cbor).sax_parse(input_format_t::cbor, &sdp, strict, tag_handler); // cppcheck-suppress[accessMoved]
        return res ? result : basic_json(value_t::discarded);
    }

NLOHMANN_JSON_NAMESPACE_END
