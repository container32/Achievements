# ----------------------------------------------------
# json.parse(text[, reviver])
# ----------------------------------------------------
var parse = func(text, reviver = nil) {
    if (typeof(text) != "scalar" or isnum(text)) {
        die("json.parse: argument must be a string");
    }

    var idx = 0;
    var len = size(text);

    var skip_ws = func {
        while (idx < len) {
            var c = substr(text, idx, 1);
            if (c == " " or c == "\t" or c == "\n" or c == "\r") {
                idx += 1;
            } else {
                break;
            }
        }
    };

    var parse_string = func {
        idx += 1; # Skip opening quote '"'
        var buf = "";
        while (idx < len) {
            var c = substr(text, idx, 1);
            if (c == "\"") {
                idx += 1;
                return buf;
            }
            if (c == "\\") {
                idx += 1;
                if (idx >= len) die("json.parse: unexpected end of escape at " ~ idx);
                var esc = substr(text, idx, 1);
                idx += 1;
                if (esc == "\"") buf ~= "\"";
                elsif (esc == "\\") buf ~= "\\";
                elsif (esc == "/") buf ~= "/";
                elsif (esc == "b") buf ~= "\b";
                elsif (esc == "f") buf ~= "\f";
                elsif (esc == "n") buf ~= "\n";
                elsif (esc == "r") buf ~= "\r";
                elsif (esc == "t") buf ~= "\t";
                elsif (esc == "u") {
                    if (idx + 4 > len) die("json.parse: invalid unicode escape at " ~ idx);
                    var hex = substr(text, idx, 4);
                    idx += 4;
                    var code = 0;
                    for (var i = 0; i < 4; i += 1) {
                        var ch = substr(hex, i, 1);
                        var d = -1;
                        if (cmp(ch, "0") >= 0 and cmp(ch, "9") <= 0) d = num(ch);
                        elsif (cmp(ch, "a") >= 0 and cmp(ch, "f") <= 0) d = 10 + find(ch, "abcdef");
                        elsif (cmp(ch, "A") >= 0 and cmp(ch, "F") <= 0) d = 10 + find(ch, "ABCDEF");
                        else die("json.parse: invalid hex digit '" ~ ch ~ "'");
                        code = code * 16 + d;
                    }
                    buf ~= utf8.chstr(code);
                } else {
                    die("json.parse: invalid escape sequence '\\" ~ esc ~ "'");
                }
            } else {
                buf ~= c;
                idx += 1;
            }
        }
        die("json.parse: unterminated string literal");
    };

    var parse_number = func {
        var start = idx;
        if (idx < len and substr(text, idx, 1) == "-") idx += 1;

        while (idx < len) {
            var c = substr(text, idx, 1);
            if (cmp(c, "0") >= 0 and cmp(c, "9") <= 0) idx += 1;
            else break;
        }
        if (idx < len and substr(text, idx, 1) == ".") {
            idx += 1;
            while (idx < len) {
                var c = substr(text, idx, 1);
                if (cmp(c, "0") >= 0 and cmp(c, "9") <= 0) idx += 1;
                else break;
            }
        }
        if (idx < len) {
            var c = substr(text, idx, 1);
            if (c == "e" or c == "E") {
                idx += 1;
                if (idx < len) {
                    var sign = substr(text, idx, 1);
                    if (sign == "+" or sign == "-") idx += 1;
                }
                while (idx < len) {
                    var d = substr(text, idx, 1);
                    if (cmp(d, "0") >= 0 and cmp(d, "9") <= 0) idx += 1;
                    else break;
                }
            }
        }

        var num_str = substr(text, start, idx - start);
        var val = num(num_str);
        if (val == nil) die("json.parse: invalid number '" ~ num_str ~ "'");
        return val;
    };

    var parse_value = nil;

    var parse_array = func {
        idx += 1; # Skip '['
        var arr = [];
        skip_ws();
        if (idx < len and substr(text, idx, 1) == "]") {
            idx += 1;
            return arr;
        }
        while (1) {
            append(arr, parse_value());
            skip_ws();
            if (idx >= len) die("json.parse: unexpected end of array");
            var c = substr(text, idx, 1);
            if (c == ",") {
                idx += 1;
            } elsif (c == "]") {
                idx += 1;
                break;
            } else {
                die("json.parse: expected ',' or ']' at " ~ idx);
            }
        }
        return arr;
    };

    var parse_object = func {
        idx += 1; # Skip '{'
        var obj = {};
        skip_ws();
        if (idx < len and substr(text, idx, 1) == "}") {
            idx += 1;
            return obj;
        }
        while (1) {
            skip_ws();
            if (idx >= len or substr(text, idx, 1) != "\"") {
                die("json.parse: expected string key at " ~ idx);
            }
            var k = parse_string();
            skip_ws();
            if (idx >= len or substr(text, idx, 1) != ":") {
                die("json.parse: expected ':' after property key at " ~ idx);
            }
            idx += 1; # Skip ':'
            obj[k] = parse_value();
            skip_ws();
            if (idx >= len) die("json.parse: unexpected end of object");
            var c = substr(text, idx, 1);
            if (c == ",") {
                idx += 1;
            } elsif (c == "}") {
                idx += 1;
                break;
            } else {
                die("json.parse: expected ',' or '}' at " ~ idx);
            }
        }
        return obj;
    };

    parse_value = func {
        skip_ws();
        if (idx >= len) die("json.parse: unexpected end of input");
        var c = substr(text, idx, 1);

        if (c == "\"") return parse_string();
        if (c == "{") return parse_object();
        if (c == "[") return parse_array();
        if (c == "t") {
            if (substr(text, idx, 4) == "true") { idx += 4; return 1; }
            die("json.parse: unexpected token at " ~ idx);
        }
        if (c == "f") {
            if (substr(text, idx, 5) == "false") { idx += 5; return 0; }
            die("json.parse: unexpected token at " ~ idx);
        }
        if (c == "n") {
            if (substr(text, idx, 4) == "null") { idx += 4; return nil; }
            die("json.parse: unexpected token at " ~ idx);
        }
        if (c == "-" or (cmp(c, "0") >= 0 and cmp(c, "9") <= 0)) return parse_number();

        die("json.parse: unexpected character '" ~ c ~ "' at index " ~ idx);
    };

    var result = parse_value();
    skip_ws();
    if (idx < len) die("json.parse: unexpected extra characters after JSON");

    # Support reviver(key, value)
    if (typeof(reviver) == "func") {
        var walk = func(holder, key) {
            var val = holder[key];
            var t = typeof(val);
            if (t == "hash") {
                foreach (var k; keys(val)) {
                    val[k] = walk(val, k);
                }
            } elsif (t == "vector") {
                for (var i = 0; i < size(val); i += 1) {
                    val[i] = walk(val, i);
                }
            }
            return reviver(key, val);
        };
        return walk({ "": result }, "");
    }

    return result;
};

# ----------------------------------------------------
# json.stringify(value[, replacer[, space]])
# ----------------------------------------------------
var stringify = func(value, replacer = nil, space = nil) {
    var replacer_fn = nil;
    var prop_filter = nil;
    if (typeof(replacer) == "func") {
        replacer_fn = replacer;
    } elsif (typeof(replacer) == "vector") {
        prop_filter = replacer;
    }

    var gap = "";
    if (isnum(space)) {
        var count = math.clamp(int(space), 0, 10);
        for (var i = 0; i < count; i += 1) gap ~= " ";
    } elsif (typeof(space) == "scalar") {
        gap = substr(space, 0, 10);
    }

    var escape_str = func(s) {
        var out = "\"";
        var slen = size(s);
        for (var i = 0; i < slen; i += 1) {
            var c = substr(s, i, 1);
            if (c == "\"") out ~= "\\\"";
            elsif (c == "\\") out ~= "\\\\";
            elsif (c == "\n") out ~= "\\n";
            elsif (c == "\r") out ~= "\\r";
            elsif (c == "\t") out ~= "\\t";
            elsif (c == "\b") out ~= "\\b";
            elsif (c == "\f") out ~= "\\f";
            else out ~= c;
        }
        return out ~ "\"";
    };

    var serialize = nil;
    serialize = func(key, holder, indent) {
        var val = holder[key];
        if (replacer_fn != nil) {
            val = replacer_fn(key, val);
        }

        var t = typeof(val);
        if (t == "nil") return "null";
        if (t == "scalar") {
            if (isnum(val)) {
                # JS spec: NaN and Infinity are converted to null
                if (val != val or val == 1/0 or val == -1/0) return "null";
                return str(val);
            }
            return escape_str(val);
        }
        if (t == "vector") {
            if (size(val) == 0) return "[]";
            var sub_indent = indent ~ gap;
            var items = [];
            for (var i = 0; i < size(val); i += 1) {
                var res = serialize(i, val, sub_indent);
                append(items, res == nil ? "null" : res);
            }
            if (gap != "") {
                return "[\n" ~ sub_indent ~ string.join(",\n" ~ sub_indent, items) ~ "\n" ~ indent ~ "]";
            }
            return "[" ~ string.join(",", items) ~ "]";
        }
        if (t == "hash") {
            var sub_indent = indent ~ gap;
            var target_keys = prop_filter != nil ? prop_filter : keys(val);
            var entries = [];
            var colon = gap != "" ? ": " : ":";

            foreach (var k; target_keys) {
                if (contains(val, k)) {
                    var res = serialize(k, val, sub_indent);
                    if (res != nil) {
                        append(entries, escape_str("" ~ k) ~ colon ~ res);
                    }
                }
            }
            if (size(entries) == 0) return "{}";
            if (gap != "") {
                return "{\n" ~ sub_indent ~ string.join(",\n" ~ sub_indent, entries) ~ "\n" ~ indent ~ "}";
            }
            return "{" ~ string.join(",", entries) ~ "}";
        }

        # Unsupported types like functions return nil (omitted in hashes, converted to null in vectors)
        return nil;
    };

    var root = { "": value };
    return serialize("", root, "");
};
