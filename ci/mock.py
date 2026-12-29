# 测试用：假的 DeepSeek 服务器。记下软件发来的每个请求，再按 DeepSeek 的格式回答
import json, ssl, sys, http.server
log = open(sys.argv[1], "a", buffering=1)
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def reply(self, obj):
        b = json.dumps(obj).encode()
        self.send_response(200); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        log.write(json.dumps({"path": self.path, "host": self.headers.get("Host"), "auth": self.headers.get("Authorization")}) + "\n")
        self.reply({"is_available": True, "balance_infos": [{"currency": "CNY", "total_balance": "12.34", "granted_balance": "0.00", "topped_up_balance": "12.34"}]})
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        parts = body["messages"][1]["content"]
        text = " ".join(p.get("text", "") for p in parts)
        images = [p["image_url"]["url"][:40] for p in parts if p["type"] == "image_url"]
        log.write(json.dumps({"path": self.path, "host": self.headers.get("Host"), "auth": self.headers.get("Authorization"),
            "body": {k: v for k, v in body.items() if k != "messages"}, "images": images,
            "says_json": "json" in (body["messages"][0]["content"] + text).lower(),
            "bilibili": "bilibili" in text.lower(), "text": text[:6000]}, ensure_ascii=False) + "\n")
        out = {"assessment": "distracted", "suggested_action": "nudge", "confidence": 0.95, "reason_tags": ["entertainment"],
               "nudge": "你刚才说要查资料，先回到搜索页吧。", "reply": "收到（这是测试服务器的回答）。"}
        self.reply({"id": "x", "object": "chat.completion", "model": "deepseek-flash",
            "choices": [{"index": 0, "finish_reason": "stop", "message": {"role": "assistant", "content": json.dumps(out, ensure_ascii=False)}}],
            "usage": {"prompt_tokens": 100, "completion_tokens": 20, "total_tokens": 120}})
s = http.server.ThreadingHTTPServer(("127.0.0.1", 443), H)
c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); c.load_cert_chain(sys.argv[2], sys.argv[3])
s.socket = c.wrap_socket(s.socket, server_side=True); s.serve_forever()
