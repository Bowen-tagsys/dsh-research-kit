#!/usr/bin/env python3
"""把 OpenAI 兼容端点（默认 OpenCode Go）的实时模型列表同步进 DSH profile。

为什么需要它：
  pi-ai 对已知 provider 直接使用随包发布的静态目录，不发网络请求，
  导致模型列表随 DSH 版本变旧（下线模型仍显示、新模型看不到）。
  本脚本拉一次 GET /models，生成显式 models 列表，写入自定义 provider，
  让选择器始终显示线上真实可用的模型。

用法：
  export OPENCODE_GO_API_KEY="your-key"
  python3 models_sync.py            # 同步并写入 profile
  python3 models_sync.py --dry-run  # 只打印将要写入的内容，不改文件
  python3 models_sync.py --check    # 只比较线上与 profile 的差异，不写
"""
import json
import os
import re
import shutil
import sys
import time
import urllib.request

import yaml

HOME = os.path.expanduser("~")
PROFILE = os.environ.get(
    "DSH_PROFILE_PATCH",
    os.path.join(HOME, ".dsh/profiles/desktop/cordis.patch.yml"),
)
ENDPOINT = os.environ.get("DSH_MODELS_ENDPOINT", "https://opencode.ai/inference/go/v1/models")
BASE_URL = os.environ.get("DSH_MODELS_BASE_URL", "https://opencode.ai/inference/go/v1")
PROVIDER_ID = os.environ.get("DSH_MODELS_PROVIDER_ID", "opencode-live")
DISPLAY = os.environ.get("DSH_MODELS_DISPLAY", "OpenCode Go (Live)")
API_KEY_ENV = os.environ.get("DSH_MODELS_API_KEY_ENV", "OPENCODE_GO_API_KEY")


class JsExpr(str):
    pass


class Loader(yaml.SafeLoader):
    pass


Loader.add_multi_constructor("tag:yaml.org,2002:js", lambda l, s, n: JsExpr(l.construct_scalar(n)))


class Dumper(yaml.SafeDumper):
    pass


Dumper.add_representer(JsExpr, lambda d, v: d.represent_scalar("tag:yaml.org,2002:js", str(v)))


def load_yaml(text):
    return yaml.load(text, Loader=Loader)


def dump_yaml(obj):
    return yaml.dump(obj, Dumper=Dumper, allow_unicode=True, sort_keys=False,
                     default_flow_style=False, width=4096)


def api_key():
    key = os.environ.get(API_KEY_ENV)
    if key:
        return key
    raise SystemExit(f"请先设置环境变量 {API_KEY_ENV}")


def fetch_models():
    req = urllib.request.Request(ENDPOINT, headers={
        "Authorization": f"Bearer {api_key()}",
        "User-Agent": "dsh-models-sync/1.0",
    })
    body = json.loads(urllib.request.urlopen(req, timeout=30).read().decode())
    return body.get("data") or body.get("models") or []


def to_entry(m):
    limit = m.get("limit") or {}
    caps = (m.get("capabilities") or {}).get("reasoning") or {}
    entry = {"id": m["id"], "name": m.get("name") or m["id"]}
    if limit.get("context"):
        entry["contextWindow"] = int(limit["context"])
    if limit.get("output"):
        entry["maxTokens"] = int(limit["output"])
    efforts = caps.get("effort") or []
    if caps.get("supported") and efforts:
        entry["reasoningEfforts"] = {e: e for e in efforts}
    elif caps.get("supported") is False:
        entry["reasoningEfforts"] = False
    return entry


def provider_block(models):
    return {
        "displayName": DISPLAY,
        "apiKeyEnv": API_KEY_ENV,
        "api": "openai-completions",
        "baseURL": BASE_URL,
        "models": models,
    }


def replace_entry(text, entry_id, new_yaml):
    m = re.search(rf"(?m)^- id: {re.escape(entry_id)}\s*$", text)
    if not m:
        raise SystemExit(f"profile 里找不到 - id: {entry_id}")
    start = m.start()
    nxt = re.search(r"(?m)^- id: ", text[m.end():])
    end = m.end() + nxt.start() if nxt else len(text)
    return text[:start] + new_yaml.rstrip() + "\n" + text[end:].lstrip("\n")


def main():
    dry = "--dry-run" in sys.argv
    check = "--check" in sys.argv
    models = sorted((to_entry(m) for m in fetch_models()), key=lambda e: e["id"])

    text = open(PROFILE, encoding="utf-8").read()
    doc = load_yaml(text)
    row = next((e for e in doc if e.get("id") == "llm-pi-ai"), None)
    if row is None:
        raise SystemExit("profile 里没有 llm-pi-ai 条目")

    current = (row.get("config", {}).get("providers") or {}).get(PROVIDER_ID)
    cur_ids = sorted(m["id"] for m in (current or {}).get("models", []))
    new_ids = sorted(m["id"] for m in models)
    added = [i for i in new_ids if i not in cur_ids]
    removed = [i for i in cur_ids if i not in new_ids]

    if check:
        print(f"线上 {len(new_ids)} 个 / profile {len(cur_ids)} 个")
        print("新增：", ", ".join(added) or "无")
        print("移除：", ", ".join(removed) or "无")
        return 0

    row.setdefault("config", {}).setdefault("providers", {})[PROVIDER_ID] = provider_block(models)
    new_text = replace_entry(text, "llm-pi-ai", dump_yaml([row]))
    if dry:
        i = new_text.find(PROVIDER_ID)
        print(new_text[max(0, i - 200):i + 900])
        return 0

    backup = PROFILE + ".bak-models-" + time.strftime("%Y%m%d-%H%M%S")
    shutil.copy2(PROFILE, backup)
    open(PROFILE, "w", encoding="utf-8").write(new_text)
    print(f"已写入 {PROVIDER_ID}：{len(models)} 个模型")
    print(f"新增 {len(added)} 个" + (f"：{', '.join(added[:6])}…" if added else ""))
    print(f"移除 {len(removed)} 个" + (f"：{', '.join(removed[:6])}…" if removed else ""))
    print(f"备份：{backup}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
