-- Fast JSON reader and writer for Lucid modules
local M = {}

local escapes = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }

local function unescape(s)
    return (string.gsub(s, '\\(["\\/bfnrtu])(%x?%x?%x?%x?)', function(c, hex)
        if c == "u" and #hex == 4 then
            return utf8.char(tonumber(hex, 16))
        end
        return (escapes[c] or c) .. hex
    end))
end

function M.decode(str)
    if type(str) ~= "string" or str == "" then
        error("empty JSON input", 0)
    end

    -- Extract all strings first so structural replacement never touches string contents
    local strings = {}
    local masked = string.gsub(str, '"((?:\\.|[^"\\])*)"', function(inner)
        -- Lua patterns lack (?:...), so match escaped chars properly below
        return ""
    end)

    -- Proper Lua-pattern string masking
    strings = {}
    local pos, len, parts = 1, #str, {}
    while pos <= len do
        local q1 = string.find(str, '"', pos, true)
        if not q1 then
            parts[#parts + 1] = string.sub(str, pos)
            break
        end
        parts[#parts + 1] = string.sub(str, pos, q1 - 1)
        local scan = q1 + 1
        while scan <= len do
            local hit = string.find(str, '["\\]', scan)
            if not hit then error("unterminated string", 0) end
            if string.sub(str, hit, hit) == '"' then
                strings[#strings + 1] = unescape(string.sub(str, q1 + 1, hit - 1))
                parts[#parts + 1] = "__S" .. #strings .. "__"
                pos = hit + 1
                break
            end
            scan = hit + 2
        end
    end

    local code = table.concat(parts)
    -- Convert JSON tokens to valid Lua table syntax
    code = string.gsub(code, "%[", "{")
    code = string.gsub(code, "%]", "}")
    code = string.gsub(code, "(__S%d+__)%s*:", "[%1]=")
    code = string.gsub(code, "%f[%a]null%f[%A]", "nil")
    code = string.gsub(code, "__S(%d+)__", function(idx)
        return string.format("%q", strings[tonumber(idx)])
    end)

    local chunk, err = load("return " .. code, "=json", "t", {})
    if not chunk then
        error("JSON parse error: " .. tostring(err), 0)
    end
    local ok, res = pcall(chunk)
    if not ok then
        error("JSON eval error: " .. tostring(res), 0)
    end
    return res
end

function M.encode(v)
    local t = type(v)
    if t == "table" then
        local parts = {}
        if #v > 0 or next(v) == nil then
            for i = 1, #v do parts[i] = M.encode(v[i]) end
            return "[" .. table.concat(parts, ",") .. "]"
        end
        for k, x in pairs(v) do
            parts[#parts + 1] = M.encode(tostring(k)) .. ":" .. M.encode(x)
        end
        return "{" .. table.concat(parts, ",") .. "}"
    elseif t == "string" then
        return '"' .. (string.gsub(v, '[%c"\\]', function(c) return string.format("\\u%04x", string.byte(c)) end)) .. '"'
    elseif t == "number" or t == "boolean" then
        return tostring(v)
    end
    return "null"
end

return M

