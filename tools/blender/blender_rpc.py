#!/usr/bin/env python3
"""Прямой мост к аддону BlenderMCP (сокет на 127.0.0.1:9876).

Использование:
  blender_rpc.py scene                 -> get_scene_info
  blender_rpc.py object <name>         -> get_object_info
  blender_rpc.py code <path.py>        -> execute_code с содержимым файла
  blender_rpc.py raw '<json>'          -> отправить произвольную команду

Протокол аддона: посылаем JSON {"type":..., "params":{...}}, читаем один
JSON-ответ {"status":"success","result":...} или {"status":"error",...}.
"""
import json
import socket
import sys

HOST, PORT = "127.0.0.1", 9876


def send(cmd, timeout=60.0):
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.settimeout(timeout)
    s.connect((HOST, PORT))
    s.sendall(json.dumps(cmd).encode("utf-8"))
    buf = b""
    while True:
        try:
            chunk = s.recv(65536)
        except socket.timeout:
            break
        if not chunk:
            break
        buf += chunk
        try:
            resp = json.loads(buf.decode("utf-8"))
            s.close()
            return resp
        except json.JSONDecodeError:
            continue
    s.close()
    if not buf:
        raise RuntimeError("пустой ответ от аддона")
    return json.loads(buf.decode("utf-8"))


def main():
    if len(sys.argv) < 2:
        print("usage: blender_rpc.py scene|object <name>|code <file>|raw <json>")
        sys.exit(2)
    op = sys.argv[1]
    if op == "scene":
        cmd = {"type": "get_scene_info"}
    elif op == "object":
        cmd = {"type": "get_object_info", "params": {"name": sys.argv[2]}}
    elif op == "code":
        with open(sys.argv[2], "r", encoding="utf-8") as f:
            code = f.read()
        cmd = {"type": "execute_code", "params": {"code": code}}
    elif op == "raw":
        cmd = json.loads(sys.argv[2])
    else:
        print("unknown op:", op)
        sys.exit(2)
    resp = send(cmd)
    print(json.dumps(resp, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
