#!/usr/bin/env python3
# 数据源:出口节点/连接数从 mihomo 实时读;延迟改为「实测到 api.anthropic.com 的真实 TTFB」
# (走 Claude 同一条代理路径,能反映 TLS 握手慢/丢包,而不是只 ping 节点)。
import json, socket, http.client, time, sys, threading, subprocess
from collections import Counter

SOCK = "/tmp/verge/verge-mihomo.sock"
INTERVAL = float(sys.argv[1]) if len(sys.argv) > 1 else 3.0
PROBE_URL = "https://api.anthropic.com/"   # 只打域名根,不调用真实 API,够测路径
PROBE_EVERY = 10.0                          # 每 10s 实测一次
ANTH = ("160.79.104.", "160.79.105.")

# 阈值(秒):基于 275ms RTT 下 TLS 多次往返的合理基线
OK_MAX = 2.2     # <=2.2s 正常
WARN_MAX = 3.5   # 2.2~3.5s 偏慢易重试;>3.5s 很慢/丢包


def api(path):
    class U(http.client.HTTPConnection):
        def connect(self):
            s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            s.connect(SOCK)
            self.sock = s
    c = U("localhost")
    c.request("GET", path)
    r = c.getresponse()
    b = r.read()
    c.close()
    return r.status, b


def is_claude(m):
    p = (m.get("process") or "").lower()
    dip = m.get("destinationIP") or ""
    return ("claude" in p) or any(dip.startswith(x) for x in ANTH)


# 后台线程:定期 curl 实测到 Anthropic 的 TTFB(走 TUN,与 Claude 同路径)
probe = {"ttfb": None, "ok": None}


def prober():
    while True:
        try:
            r = subprocess.run(
                ["/usr/bin/curl", "-sS", "-o", "/dev/null",
                 "-w", "%{http_code} %{time_starttransfer}",
                 "--max-time", "8", PROBE_URL],
                capture_output=True, text=True, timeout=12)
            parts = r.stdout.strip().split()
            if len(parts) == 2 and parts[0] != "000":
                probe["ttfb"], probe["ok"] = float(parts[1]), True
            else:
                probe["ttfb"], probe["ok"] = None, False
        except Exception:
            probe["ttfb"], probe["ok"] = None, False
        time.sleep(PROBE_EVERY)


threading.Thread(target=prober, daemon=True).start()


def emit(o):
    sys.stdout.write(json.dumps(o) + "\n")
    sys.stdout.flush()


last_node = None
prev = {}
while True:
    t0 = time.time()
    try:
        _, b = api("/connections")
        conns = json.loads(b).get("connections", [])
        up = True
    except Exception:
        conns = []
        up = False

    claude_c, all_c, cur = Counter(), Counter(), {}
    for c in conns:
        ch = c.get("chains", [])
        m = c.get("metadata", {})
        cl = is_claude(m)
        if ch and ch[0] != "DIRECT":
            all_c[ch[0]] += 1
            if cl:
                claude_c[ch[0]] += 1
        if cl:
            cur[c.get("id")] = (c.get("download", 0), c.get("upload", 0))

    picker = claude_c or all_c
    node = picker.most_common(1)[0][0] if picker else last_node
    if node:
        last_node = node

    ddl = dul = 0
    for cid, (dl, ul) in cur.items():
        if cid in prev:
            ddl += max(0, dl - prev[cid][0])
            dul += max(0, ul - prev[cid][1])

    ttfb, pok = probe["ttfb"], probe["ok"]
    if not up:
        level, status, dtext = "bad", "代理未运行", "—"
    elif pok is None:
        level, status, dtext = "idle", "测量中…", "…"
    elif pok is False:
        level, status, dtext = "bad", "Anthropic 不通", "超时"
    else:
        dtext = ("%.0f ms" % (ttfb * 1000)) if ttfb < 1 else ("%.1f s" % ttfb)
        if ttfb <= OK_MAX:
            level, status = "ok", "正常"
        elif ttfb <= WARN_MAX:
            level, status = "warn", "偏慢·易重试"
        else:
            level, status = "bad", "很慢·丢包"

    emit({
        "node": node or "—",
        "delayText": dtext,
        "conns": len(cur),
        "dl": round(ddl / INTERVAL),
        "ul": round(dul / INTERVAL),
        "status": status,
        "level": level,
        "t": time.strftime("%H:%M:%S"),
    })
    prev = cur
    time.sleep(max(0.3, INTERVAL - (time.time() - t0)))
