#!/usr/bin/env python3
import json, sys

def to_lua(v):
    if isinstance(v, dict):
        return "{" + ",".join(f"[{json.dumps(k)}]={to_lua(val)}" for k, val in v.items()) + "}"
    if isinstance(v, list):
        return "{" + ",".join(to_lua(x) for x in v) + "}"
    if isinstance(v, bool):
        return "true" if v else "false"
    if v is None:
        return "nil"
    if isinstance(v, (int, float)):
        return str(v)
    return json.dumps(str(v))

with open(sys.argv[1], "r", encoding="utf-8") as f:
    data = json.load(f)

with open(sys.argv[2], "w", encoding="utf-8") as f:
    f.write("return " + to_lua(data.get("binds", [])))
