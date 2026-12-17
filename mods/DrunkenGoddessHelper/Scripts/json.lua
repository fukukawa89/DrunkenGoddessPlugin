-- Minimal, fast, UTF-8 safe JSON encoder/decoder for Lua 5.4 (UE4SS)
local json = {}

local escape_char_map = {
    ["\\"] = "\\\\",
    ["\""] = "\\\"",
    ["\b"] = "\\b",
    ["\f"] = "\\f",
    ["\n"] = "\\n",
    ["\r"] = "\\r",
    ["\t"] = "\\t",
}

local function escape_char(c)
    return escape_char_map[c] or string.format("\\u%04x", c:byte())
end

local function encode_string(val)
    return '"' .. val:gsub('[%z\1-\31\\"]', escape_char) .. '"'
end

local encode_val

local function is_array(tbl)
    local max_i = 0
    local count = 0
    for k, _ in pairs(tbl) do
        if type(k) ~= "number" or k <= 0 or math.floor(k) ~= k then
            return false, 0
        end
        if k > max_i then max_i = k end
        count = count + 1
    end
    return max_i == count, count
end

local function encode_table(tbl, stack)
    if stack[tbl] then return "null" end
    if tbl.__is_array then
        local res = {}
        for i = 1, #tbl do
            res[i] = encode_val(tbl[i], stack)
        end
        return "[" .. table.concat(res, ",") .. "]"
    end
    stack[tbl] = true
    local arr, count = is_array(tbl)
    local res = {}
    if arr and count > 0 then
        for i = 1, count do
            res[i] = encode_val(tbl[i], stack)
        end
        stack[tbl] = nil
        return "[" .. table.concat(res, ",") .. "]"
    elseif next(tbl) == nil then
        stack[tbl] = nil
        return "{}"
    else
        for k, v in pairs(tbl) do
            if k ~= "__is_array" and v ~= nil then
                local ks = encode_string(tostring(k))
                local vs = encode_val(v, stack)
                res[#res + 1] = ks .. ":" .. vs
            end
        end
        stack[tbl] = nil
        return "{" .. table.concat(res, ",") .. "}"
    end
end

encode_val = function(val, stack)
    local t = type(val)
    if val == nil then
        return "null"
    elseif t == "boolean" then
        return val and "true" or "false"
    elseif t == "number" then
        if val ~= val or val == math.huge or val == -math.huge then
            return "0"
        end
        return tostring(val)
    elseif t == "string" then
        return encode_string(val)
    elseif t == "table" then
        return encode_table(val, stack)
    else
        return encode_string(tostring(val))
    end
end

function json.encode(val)
    return encode_val(val, {})
end

function json.empty_array()
    return { __is_array = true }
end

-- Decoder
local function skip_ws(str, pos)
    local _, next_pos = str:find("^[ \t\r\n]*", pos)
    return (next_pos or pos - 1) + 1
end

local decode_val

local function codepoint_to_utf8(n)
    if n <= 0x7f then
        return string.char(n)
    elseif n <= 0x7ff then
        return string.char(0xc0 + math.floor(n / 64), 0x80 + (n % 64))
    elseif n <= 0xffff then
        return string.char(
            0xe0 + math.floor(n / 4096),
            0x80 + (math.floor(n / 64) % 64),
            0x80 + (n % 64)
        )
    else
        return string.char(
            0xf0 + math.floor(n / 262144),
            0x80 + (math.floor(n / 4096) % 64),
            0x80 + (math.floor(n / 64) % 64),
            0x80 + (n % 64)
        )
    end
end

local unescape_map = {
    ['"'] = '"',
    ["\\"] = "\\",
    ["/"] = "/",
    b = "\b",
    f = "\f",
    n = "\n",
    r = "\r",
    t = "\t",
}

local function decode_string(str, pos)
    pos = pos + 1
    local out = {}
    local start = pos
    local len = #str
    while pos <= len do
        local b = str:byte(pos)
        if b == 34 then -- "
            if pos > start then out[#out + 1] = str:sub(start, pos - 1) end
            return table.concat(out), pos + 1
        elseif b == 92 then -- \
            if pos > start then out[#out + 1] = str:sub(start, pos - 1) end
            local esc = str:sub(pos + 1, pos + 1)
            if esc == "u" then
                local hex = str:sub(pos + 2, pos + 5)
                local cp = tonumber(hex, 16) or 0
                pos = pos + 6
                if cp >= 0xD800 and cp <= 0xDBFF and str:sub(pos, pos + 1) == "\\u" then
                    local hex2 = str:sub(pos + 2, pos + 5)
                    local cp2 = tonumber(hex2, 16)
                    if cp2 and cp2 >= 0xDC00 and cp2 <= 0xDFFF then
                        cp = 0x10000 + ((cp - 0xD800) * 1024) + (cp2 - 0xDC00)
                        pos = pos + 6
                    end
                end
                out[#out + 1] = codepoint_to_utf8(cp)
            else
                out[#out + 1] = unescape_map[esc] or esc
                pos = pos + 2
            end
            start = pos
        else
            pos = pos + 1
        end
    end
    error("Unterminated JSON string")
end

local function decode_number(str, pos)
    local s, e = str:find("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
    local num = tonumber(str:sub(s, e))
    return num, e + 1
end

local function decode_array(str, pos)
    pos = skip_ws(str, pos + 1)
    local arr = {}
    if str:sub(pos, pos) == "]" then
        return arr, pos + 1
    end
    local idx = 1
    while true do
        local v
        v, pos = decode_val(str, pos)
        arr[idx] = v
        idx = idx + 1
        pos = skip_ws(str, pos)
        local c = str:sub(pos, pos)
        if c == "]" then
            return arr, pos + 1
        elseif c == "," then
            pos = skip_ws(str, pos + 1)
        else
            error("Expected ',' or ']' in JSON array at " .. tostring(pos))
        end
    end
end

local function decode_object(str, pos)
    pos = skip_ws(str, pos + 1)
    local obj = {}
    if str:sub(pos, pos) == "}" then
        return obj, pos + 1
    end
    while true do
        if str:sub(pos, pos) ~= '"' then
            error("Expected string key in JSON object at " .. tostring(pos))
        end
        local k, v
        k, pos = decode_string(str, pos)
        pos = skip_ws(str, pos)
        if str:sub(pos, pos) ~= ":" then
            error("Expected ':' in JSON object at " .. tostring(pos))
        end
        pos = skip_ws(str, pos + 1)
        v, pos = decode_val(str, pos)
        obj[k] = v
        pos = skip_ws(str, pos)
        local c = str:sub(pos, pos)
        if c == "}" then
            return obj, pos + 1
        elseif c == "," then
            pos = skip_ws(str, pos + 1)
        else
            error("Expected ',' or '}' in JSON object at " .. tostring(pos))
        end
    end
end

decode_val = function(str, pos)
    pos = skip_ws(str, pos)
    local c = str:sub(pos, pos)
    if c == '"' then
        return decode_string(str, pos)
    elseif c == "{" then
        return decode_object(str, pos)
    elseif c == "[" then
        return decode_array(str, pos)
    elseif c == "t" and str:sub(pos, pos + 3) == "true" then
        return true, pos + 4
    elseif c == "f" and str:sub(pos, pos + 4) == "false" then
        return false, pos + 5
    elseif c == "n" and str:sub(pos, pos + 3) == "null" then
        return nil, pos + 4
    elseif c:match("[-%d]") then
        return decode_number(str, pos)
    else
        error("Unexpected char '" .. c .. "' in JSON at " .. tostring(pos))
    end
end

function json.decode(str)
    if not str or str == "" then return nil end
    local ok, val = pcall(decode_val, str, 1)
    if ok then return val end
    return nil
end

return json
