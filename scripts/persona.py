#!/usr/bin/env python3
"""DSH 人设规则闭环工具。

单一真源：~/.dsh/persona/rules.md（可选自动拼接 ~/.dsh/persona/rules.local.md 放个人私有规则）
落地点  ：~/.dsh/profiles/desktop/cordis.patch.yml 里的 preset-standard override
          （出厂 standard 预设的 persona 行不带 suffix，空 suffix 会遮蔽部署级后缀，
           所以必须在 preset 层给 suffix）

用法：
  persona.py build    用 rules.md（+ 可选 rules.local.md）+ 当前 DSH 出厂预设，重建 override（自动备份）
  persona.py check    检查 override 是否与出厂预设漂移、suffix 是否与规则真源一致
  persona.py verify   从最新会话日志验证 suffix 真的进了系统提示
  persona.py show     打印当前状态摘要

环境变量（可选）：
  DSH_APP_ASAR       覆盖 app.asar 路径（默认 macOS /Applications/DeepSeek Harness.app/...）
  DSH_PROFILE_PATCH  覆盖 cordis.patch.yml 路径（默认 ~/.dsh/profiles/desktop/cordis.patch.yml）
  DSH_WORKSPACE_KEY  指定 verify 时扫描的会话工作区目录名（默认自动扫描最新会话）

退出码：0 正常；1 漂移/不一致/未生效。
"""
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import time

import yaml

HOME = os.path.expanduser("~")
APP = os.environ.get(
    "DSH_APP_ASAR",
    "/Applications/DeepSeek Harness.app/Contents/Resources/app.asar",
)
PROFILE = os.environ.get(
    "DSH_PROFILE_PATCH",
    os.path.join(HOME, ".dsh/profiles/desktop/cordis.patch.yml"),
)
RULES = os.path.join(HOME, ".dsh/persona/rules.md")
RULES_LOCAL = os.path.join(HOME, ".dsh/persona/rules.local.md")
SESSIONS_ROOT = os.path.join(HOME, ".dsh/sessions")
WORKSPACE_KEY = os.environ.get("DSH_WORKSPACE_KEY", "")
PRESET_ID = "preset-standard"
MARK_BEGIN = "# >>> persona-preset BEGIN（由 ~/.dsh/scripts/persona.py build 生成，勿手改） >>>"
MARK_END = "# <<< persona-preset END <<<"


# ---------- YAML with !!js ----------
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
                     default_flow_style=False, width=1000)


# ---------- asar ----------
def asar_tree():
    if not os.path.exists(APP):
        raise SystemExit(f"找不到 DSH app.asar：{APP}\n可通过 DSH_APP_ASAR 环境变量指定。")
    with open(APP, "rb") as f:
        f.read(4)
        header_pickle_size = struct.unpack("<I", f.read(4))[0]
        f.read(4)
        str_len = struct.unpack("<I", f.read(4))[0]
        raw = f.read(str_len)
        tree = json.loads(raw.decode("utf-8"))
    # ASAR payload starts after the 8-byte outer pickle header + 4-byte-aligned header_pickle_size.
    return tree, 8 + header_pickle_size, header_pickle_size


def asar_read(tree, base, path):
    node = tree
    for part in path.strip("/").split("/"):
        node = node["files"][part]
    with open(APP, "rb") as f:
        f.seek(base + int(node["offset"]))
        return f.read(node["size"]).decode("utf-8", "replace")


def shipped_preset():
    tree, base, _ = asar_tree()
    text = asar_read(tree, base, "dsh/node_modules/@deepseek-ai/dsh-web-app/presets/standard.patch.yml")
    doc = load_yaml(text)
    for block in doc:
        for row in block.get("insert", []):
            if row.get("id") == PRESET_ID:
                return row
    raise SystemExit("出厂的 standard 预设里找不到 preset-standard 行")


# ---------- domain ----------
def rules_text():
    if not os.path.exists(RULES):
        raise SystemExit(f"规则真源不存在：{RULES}")
    base = open(RULES, encoding="utf-8").read()
    if os.path.exists(RULES_LOCAL):
        extra = open(RULES_LOCAL, encoding="utf-8").read().strip()
        if extra:
            base = base.rstrip() + "\n\n" + extra + "\n"
    return base


def persona_row(row):
    for p in row["config"]["plugins"]:
        if p.get("id") == "persona":
            return p
    raise SystemExit("预设里没有 persona 行")


def build():
    rules = rules_text()
    row = shipped_preset()
    persona_row(row)["config"]["suffix"] = rules
    block = MARK_BEGIN + "\n" + dump_yaml([row]).rstrip() + "\n" + MARK_END + "\n"
    text = open(PROFILE, encoding="utf-8").read()
    if MARK_BEGIN in text and MARK_END in text:
        start = text.index(MARK_BEGIN)
        end = text.index(MARK_END) + len(MARK_END) + 1
        new = text[:start] + block + text[end:]
    else:
        m = re.search(r"(?m)^- id: preset-standard$", text)
        if m:
            start = m.start()
            nxt = re.search(r"(?m)^- id: ", text[m.end():])
            end = m.end() + nxt.start() if nxt else len(text)
            text = text[:start] + text[end:]
        new = text.rstrip() + "\n\n" + block
    try:
        parsed = load_yaml(new)
    except yaml.YAMLError as exc:
        print(f"错误：生成的 override 无法通过 YAML 解析，已放弃写盘：{exc}", file=sys.stderr)
        return 1
    if not isinstance(parsed, list) or not any(
        isinstance(r, dict) and r.get("id") == PRESET_ID for r in parsed
    ):
        print("错误：生成的 override 解析后不是包含 preset-standard 行的列表，已放弃写盘", file=sys.stderr)
        return 1

    backup = PROFILE + ".bak-persona-" + time.strftime("%Y%m%d-%H%M%S")
    shutil.copy2(PROFILE, backup)
    open(PROFILE, "w", encoding="utf-8").write(new)
    local_note = "（含 rules.local.md）" if os.path.exists(RULES_LOCAL) else ""
    print(f"已重建 override（{len(rules)} 字符 suffix{local_note}）→ {PROFILE}")
    print(f"备份：{backup}")
    return 0


def current_row():
    doc = load_yaml(open(PROFILE, encoding="utf-8").read())
    for row in doc:
        if row.get("id") == PRESET_ID:
            return row
    return None


def _strip_suffix(row):
    row = json.loads(json.dumps(row))
    persona_row(row)["config"].pop("suffix", None)
    return row


def check():
    rules = rules_text()
    ship = shipped_preset()
    cur = current_row()
    problems = []
    if cur is None:
        problems.append("profile 里没有 preset-standard override")
    else:
        if _strip_suffix(cur) != _strip_suffix(ship):
            a = _strip_suffix(cur)["config"]["plugins"]
            b = _strip_suffix(ship)["config"]["plugins"]
            ida = [p.get("id") for p in a]
            idb = [p.get("id") for p in b]
            if ida != idb:
                problems.append(f"插件列表漂移：profile={ida} 出厂={idb}")
            else:
                for pa, pb in zip(a, b):
                    if pa != pb:
                        problems.append(f"插件配置漂移：{pa.get('id')}")
        if persona_row(cur)["config"].get("suffix") != rules:
            problems.append("suffix 与 rules.md 不一致")
    if problems:
        print("检查失败：")
        for p in problems:
            print("  -", p)
        print("修复：运行 persona.py build，然后重启 DSH")
        return 1
    print("检查通过：override 与出厂预设一致，suffix 与规则真源一致")
    print(f"  插件数 {len(cur['config']['plugins'])}｜suffix {len(rules)} 字符")
    return 0


def _decompress(path):
    return subprocess.run(["zstd", "-dc", path], capture_output=True).stdout.decode("utf-8", "replace")


def _collect_session_files():
    if not os.path.isdir(SESSIONS_ROOT):
        return []
    roots = (
        [os.path.join(SESSIONS_ROOT, WORKSPACE_KEY)]
        if WORKSPACE_KEY
        else [
            os.path.join(SESSIONS_ROOT, d)
            for d in os.listdir(SESSIONS_ROOT)
            if os.path.isdir(os.path.join(SESSIONS_ROOT, d))
        ]
    )
    files = []
    for root in roots:
        if not os.path.isdir(root):
            continue
        for d in os.listdir(root):
            sub = os.path.join(root, d)
            if not os.path.isdir(sub):
                continue
            for name in os.listdir(sub):
                if name.endswith(".zstd"):
                    files.append(os.path.join(sub, name))
    files.sort(key=os.path.getmtime, reverse=True)
    return files


def verify():
    files = _collect_session_files()
    if not files:
        print(f"没有找到会话日志（目录：{SESSIONS_ROOT}）")
        return 1
    rules = rules_text().strip()
    head = rules.splitlines()[0].strip()
    tail = rules[-40:]
    for f in files[:6]:
        text = _decompress(f)
        last = None
        for line in text.splitlines():
            if '"type":"system/message"' in line:
                last = line
        if last is None:
            continue
        ev = json.loads(last)
        content = ev["data"]["message"]["content"]
        t = content if isinstance(content, str) else "".join(b.get("text", "") for b in content)
        ok = head in t and tail in t
        print(f"{os.path.basename(os.path.dirname(f))[:8]}  seq={ev.get('seq')} turn={ev['data'].get('turn')} "
              f"chars={len(t)} suffix={'有' if ok else '无'}")
        if ok:
            print("验证通过：suffix 已进入最新系统提示，且与规则真源一致")
            return 0
    print("验证失败：最近 6 个会话的系统提示里都没有 suffix；需要重启 DSH 并开新会话")
    return 1


def show():
    rules = rules_text()
    cur = current_row()
    print(f"rules.md         : {len(rules)} 字符（local={'有' if os.path.exists(RULES_LOCAL) else '无'}）")
    print(f"profile          : {PROFILE}")
    print(f"override 存在    : {cur is not None}")
    if cur:
        print(f"  persona.prefix : {persona_row(cur)['config'].get('prefix')}")
        print(f"  persona.suffix : {len(persona_row(cur)['config'].get('suffix') or '')} 字符")
        print(f"  插件数         : {len(cur['config']['plugins'])}")
    return 0


def main():
    cmds = {"build": build, "check": check, "verify": verify, "show": show}
    cmd = sys.argv[1] if len(sys.argv) > 1 else "show"
    if cmd in ("-h", "--help", "help"):
        print(__doc__.strip())
        return 0
    if cmd not in cmds:
        print(f"未知子命令：{cmd}", file=sys.stderr)
        print("用法：persona.py [build|check|verify|show]", file=sys.stderr)
        print("  build   用 rules.md + 出厂预设重建 override（自动备份，写盘前做 YAML 自校验）", file=sys.stderr)
        print("  check   检查 override 是否与出厂预设漂移、suffix 是否与 rules.md 一致", file=sys.stderr)
        print("  verify  从最新会话日志确认 suffix 已进入系统提示", file=sys.stderr)
        print("  show    打印当前状态摘要（默认）", file=sys.stderr)
        return 2
    return cmds[cmd]()


if __name__ == "__main__":
    sys.exit(main())
