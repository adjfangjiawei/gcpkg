#pragma once
// nlohmann-json atom extraction: out-of-class template definitions (binary-bson)
// generated from the sha256-verified upstream source; do not edit

#include <nlohmann/detail/output/binary_writer.hpp>

NLOHMANN_JSON_NAMESPACE_BEGIN
namespace detail {

template<typename BasicJsonType, typename CharType>
inline void binary_writer<BasicJsonType, CharType>::write_bson(const BasicJsonType& j)
{
        switch (j.type())
        {
            case value_t::object:
            {
                write_bson_object(*j.m_data.m_value.object);
                break;
            }

            case value_t::null:
            case value_t::array:
            case value_t::string:
            case value_t::boolean:
            case value_t::number_integer:
            case value_t::number_unsigned:
            case value_t::number_float:
            case value_t::binary:
            case value_t::discarded:
            default:
            {
                JSON_THROW(type_error::create(317, concat("to serialize to BSON, top-level type must be object, but is ", j.type_name()), &j));
            }
        }
    }

template<typename BasicJsonType, typename CharType>
inline void binary_writer<BasicJsonType, CharType>::write_bson_entry_header(const string_t& name, const std::uint8_t element_type)
{
        oa->write_character(to_char_type(element_type)); // boolean
        oa->write_characters(
            reinterpret_cast<const CharType*>(name.c_str()),
            name.size() + 1u);
    }

template<typename BasicJsonType, typename CharType>
inline void binary_writer<BasicJsonType, CharType>::write_bson_boolean(const string_t& name, const bool value)
{
        write_bson_entry_header(name, 0x08);
        oa->write_character(value ? to_char_type(0x01) : to_char_type(0x00));
    }

template<typename BasicJsonType, typename CharType>
inline void binary_writer<BasicJsonType, CharType>::write_bson_double(const string_t& name, const double value)
{
        write_bson_entry_header(name, 0x01);
        write_number<double>(value, true);
    }

template<typename BasicJsonType, typename CharType>
inline void binary_writer<BasicJsonType, CharType>::write_bson_string(const string_t& name, const string_t& value)
{
        write_bson_entry_header(name, 0x02);

        write_number<std::int32_t>(static_cast<std::int32_t>(value.size() + 1ul), true);
        oa->write_characters(
            reinterpret_cast<const CharType*>(value.c_str()),
            value.size() + 1);
    }

template<typename BasicJsonType, typename CharType>
inline void binary_writer<BasicJsonType, CharType>::write_bson_null(const string_t& name)
{
        write_bson_entry_header(name, 0x0A);
    }

template<typename BasicJsonType, typename CharType>
inline void binary_writer<BasicJsonType, CharType>::write_bson_integer(const string_t& name, const std::int64_t value)
{
        if ((std::numeric_limits<std::int32_t>::min)() <= value && value <= (std::numeric_limits<std::int32_t>::max)())
        {
            write_bson_entry_header(name, 0x10); // int32
            write_number<std::int32_t>(static_cast<std::int32_t>(value), true);
        }
        else
        {
            write_bson_entry_header(name, 0x12); // int64
            write_number<std::int64_t>(static_cast<std::int64_t>(value), true);
        }
    }

template<typename BasicJsonType, typename CharType>
inline void binary_writer<BasicJsonType, CharType>::write_bson_unsigned(const string_t& name, const BasicJsonType& j)
{
        if (j.m_data.m_value.number_unsigned <= static_cast<std::uint64_t>((std::numeric_limits<std::int32_t>::max)()))
        {
            write_bson_entry_header(name, 0x10 /* int32 */);
            write_number<std::int32_t>(static_cast<std::int32_t>(j.m_data.m_value.number_unsigned), true);
        }
        else if (j.m_data.m_value.number_unsigned <= static_cast<std::uint64_t>((std::numeric_limits<std::int64_t>::max)()))
        {
            write_bson_entry_header(name, 0x12 /* int64 */);
            write_number<std::int64_t>(static_cast<std::int64_t>(j.m_data.m_value.number_unsigned), true);
        }
        else
        {
            write_bson_entry_header(name, 0x11 /* uint64 */);
            write_number<std::uint64_t>(static_cast<std::uint64_t>(j.m_data.m_value.number_unsigned), true);
        }
    }

template<typename BasicJsonType, typename CharType>
inline void binary_writer<BasicJsonType, CharType>::write_bson_object_entry(const string_t& name, const typename BasicJsonType::object_t& value)
{
        write_bson_entry_header(name, 0x03); // object
        write_bson_object(value);
    }

template<typename BasicJsonType, typename CharType>
inline void binary_writer<BasicJsonType, CharType>::write_bson_array(const string_t& name, const typename BasicJsonType::array_t& value)
{
        write_bson_entry_header(name, 0x04); // array
        write_number<std::int32_t>(static_cast<std::int32_t>(calc_bson_array_size(value)), true);

        std::size_t array_index = 0ul;

        for (const auto& el : value)
        {
            write_bson_element(std::to_string(array_index++), el);
        }

        oa->write_character(to_char_type(0x00));
    }

template<typename BasicJsonType, typename CharType>
inline void binary_writer<BasicJsonType, CharType>::write_bson_binary(const string_t& name, const binary_t& value)
{
        write_bson_entry_header(name, 0x05);

        write_number<std::int32_t>(static_cast<std::int32_t>(value.size()), true);
        write_number(value.has_subtype() ? static_cast<std::uint8_t>(value.subtype()) : static_cast<std::uint8_t>(0x00));

        oa->write_characters(reinterpret_cast<const CharType*>(value.data()), value.size());
    }

template<typename BasicJsonType, typename CharType>
inline void binary_writer<BasicJsonType, CharType>::write_bson_element(const string_t& name, const BasicJsonType& j)
{
        switch (j.type())
        {
            case value_t::object:
                return write_bson_object_entry(name, *j.m_data.m_value.object);

            case value_t::array:
                return write_bson_array(name, *j.m_data.m_value.array);

            case value_t::binary:
                return write_bson_binary(name, *j.m_data.m_value.binary);

            case value_t::boolean:
                return write_bson_boolean(name, j.m_data.m_value.boolean);

            case value_t::number_float:
                return write_bson_double(name, j.m_data.m_value.number_float);

            case value_t::number_integer:
                return write_bson_integer(name, j.m_data.m_value.number_integer);

            case value_t::number_unsigned:
                return write_bson_unsigned(name, j);

            case value_t::string:
                return write_bson_string(name, *j.m_data.m_value.string);

            case value_t::null:
                return write_bson_null(name);

            // LCOV_EXCL_START
            case value_t::discarded:
            default:
                JSON_ASSERT(false); // NOLINT(cert-dcl03-c,hicpp-static-assert,misc-static-assert)
                return;
                // LCOV_EXCL_STOP
        }
    }

template<typename BasicJsonType, typename CharType>
inline void binary_writer<BasicJsonType, CharType>::write_bson_object(const typename BasicJsonType::object_t& value)
{
        write_number<std::int32_t>(static_cast<std::int32_t>(calc_bson_object_size(value)), true);

        for (const auto& el : value)
        {
            write_bson_element(el.first, el.second);
        }

        oa->write_character(to_char_type(0x00));
    }


}  // namespace detail
NLOHMANN_JSON_NAMESPACE_END
