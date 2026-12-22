#pragma once
// nlohmann-json atom extraction: out-of-class template definitions (flatten)
// generated from the sha256-verified upstream source; do not edit

#include <nlohmann/json.hpp>

NLOHMANN_JSON_NAMESPACE_BEGIN

NLOHMANN_BASIC_JSON_TPL_DECLARATION
inline NLOHMANN_BASIC_JSON_TPL NLOHMANN_BASIC_JSON_TPL::flatten() const
{
        basic_json result(value_t::object);
        json_pointer::flatten("", *this, result);
        return result;
    }

NLOHMANN_BASIC_JSON_TPL_DECLARATION
inline NLOHMANN_BASIC_JSON_TPL NLOHMANN_BASIC_JSON_TPL::unflatten() const
{
        return json_pointer::unflatten(*this);
    }

NLOHMANN_JSON_NAMESPACE_END
