#!/usr/bin/env python3
"""原生 Word / PowerPoint 桥接（macOS AppleScript）

操作"当前打开的文档"，不写文件、不重排全文。
用法：python3 bridge.py <command> [args...]

注意：AppleScript 变量名统一用 v 前缀，避免与 Word/PowerPoint 术语冲突
（out、st、nm、tab 等都会撞）。
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
import tempfile
import os


def osa(script: str) -> str:
    p = subprocess.run(["osascript", "-e", script], capture_output=True, text=True, timeout=180)
    if p.returncode != 0:
        raise RuntimeError(p.stderr.strip() or p.stdout.strip())
    return p.stdout.strip()


def esc(s: str) -> str:
    return s.replace("\\", "\\\\").replace('"', '\\"')


def text_from_file(content: str) -> str:
    fd, path = tempfile.mkstemp(suffix=".txt")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(content)
    return path


def word_script(body: str) -> str:
    return 'tell application "Microsoft Word"\n' + body + '\nend tell'


def ppt_script(body: str) -> str:
    return 'tell application "Microsoft PowerPoint"\n' + body + '\nend tell'


# ---------------- Word ----------------

def word_info():
    script = word_script('''
        if (count of documents) is 0 then return "NO_DOC"
        set vDoc to active document
        set vName to name of vDoc
        set vPath to full name of vDoc
        set vN to count of paragraphs of text object of vDoc
        return vName & (ASCII character 9) & vPath & (ASCII character 9) & (vN as text)
    ''')
    res = osa(script)
    if res == "NO_DOC":
        print(json.dumps({"ok": False, "error": "没有打开的 Word 文档"}, ensure_ascii=False))
        return
    name, path, n = res.split("\t")
    print(json.dumps({"ok": True, "name": name, "path": path, "paragraphs": int(n)}, ensure_ascii=False))


def word_read(limit: int = 200):
    script = word_script('''
        set vDoc to active document
        set vT to text object of vDoc
        set vN to count of paragraphs of vT
        if vN > __LIMIT__ then set vN to __LIMIT__
        set vRes to {}
        repeat with vI from 1 to vN
            set vPara to paragraph vI of vT
            set vStyle to ""
            try
                set vStyle to name local of style of vPara
            end try
            set vText to content of text object of vPara
            set vRes to vRes & {(vI as text) & (ASCII character 9) & vStyle & (ASCII character 9) & vText}
        end repeat
        set AppleScript's text item delimiters to linefeed
        return vRes as text
    '''.replace("__LIMIT__", str(limit)))
    res = osa(script)
    paras = []
    for line in res.splitlines():
        parts = line.split("\t", 2)
        if len(parts) == 3:
            paras.append({"index": int(parts[0]), "style": parts[1], "text": parts[2]})
    print(json.dumps({"ok": True, "paragraphs": paras}, ensure_ascii=False))


def word_append(text: str, style: str | None):
    style = style or ""
    tf = text_from_file(text)
    style_line = f'set style of vPara to "{esc(style)}"' if style else ""
    script = word_script(f'''
        set vDoc to active document
        set vT to text object of vDoc
        set vSrc to do shell script "cat " & quoted form of "{esc(tf)}"
        set vLast to paragraph (count of paragraphs of vT) of vT
        set vIsHeading to false
        try
            set vLastStyle to name local of style of vLast
            if vLastStyle starts with "标题" or vLastStyle starts with "Heading" then set vIsHeading to true
        end try
        set vNormal to ""
        try
            set vNormal to name local of style of paragraph 1 of vT
        end try
        insert text ((ASCII character 13) & vSrc) at end of vT
        set vPara to paragraph (count of paragraphs of vT) of vT
        if "{esc(style)}" is "" and vIsHeading and vNormal is not "" then
            set style of vPara to vNormal
        end if
        {style_line}
        return "ok"
    ''')
    osa(script)
    print(json.dumps({"ok": True, "appended": True}, ensure_ascii=False))


def word_add_equation(linear: str):
    tf = text_from_file(linear)
    script = word_script(f'''
        set vDoc to active document
        set vT to text object of vDoc
        set vSrc to do shell script "cat " & quoted form of "{esc(tf)}"
        set vLast to paragraph (count of paragraphs of vT) of vT
        set vIsHeading to false
        try
            set vLastStyle to name local of style of vLast
            if vLastStyle starts with "标题" or vLastStyle starts with "Heading" then set vIsHeading to true
        end try
        set vNormal to ""
        try
            set vNormal to name local of style of paragraph 1 of vT
        end try
        insert text ((ASCII character 13) & vSrc) at end of vT
        set vPara to paragraph (count of paragraphs of vT) of vT
        if vIsHeading and vNormal is not "" then set style of vPara to vNormal
        set vRange to text object of vPara
        create new equation from range vRange in document vDoc
        return (count of math objects of vDoc) as text
    ''')
    n = osa(script)
    print(json.dumps({"ok": True, "equations": int(n)}, ensure_ascii=False))


def word_save():
    osa(word_script('save active document\nreturn "ok"'))
    print(json.dumps({"ok": True, "saved": True}, ensure_ascii=False))


def word_export_pdf(path: str):
    script = word_script(f'''
        set vDoc to active document
        print out vDoc print out range print all document output file name "{esc(path)}"
        return "ok"
    ''')
    osa(script)
    print(json.dumps({"ok": True, "pdf": path}, ensure_ascii=False))


# ---------------- PowerPoint ----------------

def ppt_info():
    script = ppt_script('''
        if (count of presentations) is 0 then return "NO_DOC"
        set vPres to active presentation
        return (name of vPres) & (ASCII character 9) & (count of slides of vPres) as text
    ''')
    res = osa(script)
    if res == "NO_DOC":
        print(json.dumps({"ok": False, "error": "没有打开的 PowerPoint 文档"}, ensure_ascii=False))
        return
    name, n = res.split("\t")
    print(json.dumps({"ok": True, "name": name, "slides": int(n)}, ensure_ascii=False))


def ppt_read():
    script = ppt_script('''
        set vPres to active presentation
        set vRes to {}
        repeat with vSi from 1 to (count of slides of vPres)
            set vSlide to slide vSi of vPres
            set vRes to vRes & {"SLIDE" & (ASCII character 9) & (vSi as text) & (ASCII character 9) & (count of shapes of vSlide)}
            repeat with vJ from 1 to (count of shapes of vSlide)
                set vShape to shape vJ of vSlide
                set vName to ""
                set vText to ""
                try
                    set vName to name of vShape
                end try
                try
                    if has text frame of vShape then set vText to content of text range of text frame of vShape
                end try
                set vRes to vRes & {(vSi as text) & (ASCII character 9) & vName & (ASCII character 9) & (left position of vShape) & (ASCII character 9) & (top of vShape) & (ASCII character 9) & (width of vShape) & (ASCII character 9) & (height of vShape) & (ASCII character 9) & vText}
            end repeat
        end repeat
        set AppleScript's text item delimiters to linefeed
        return vRes as text
    ''')
    res = osa(script)
    slides = []
    cur = None
    for line in res.splitlines():
        parts = line.split("\t")
        if parts and parts[0] == "SLIDE":
            cur = {"index": int(parts[1]), "shapes": []}
            slides.append(cur)
        elif cur is not None and len(parts) >= 7:
            cur["shapes"].append({
                "name": parts[1],
                "left": float(parts[2]), "top": float(parts[3]),
                "width": float(parts[4]), "height": float(parts[5]),
                "text": parts[6],
            })
    print(json.dumps({"ok": True, "slides": slides}, ensure_ascii=False))


def ppt_add_slide(layout: str = "blank"):
    script = ppt_script(f'''
        set vPres to active presentation
        tell vPres
            set vSlide to make new slide at end with properties {{layout:slide layout {esc(layout)}}}
        end tell
        return (count of slides of vPres) as text
    ''')
    n = osa(script)
    print(json.dumps({"ok": True, "slides": int(n)}, ensure_ascii=False))


def ppt_add_shape(slide: int, shape: str, left: float, top: float, width: float, height: float):
    script = ppt_script(f'''
        set vSlide to slide {slide} of active presentation
        tell vSlide
            set vShape to make new shape at end with properties {{auto shape type:autoshape {esc(shape)}, width:{width}, height:{height}}}
        end tell
        set left position of vShape to {left}
        set top of vShape to {top}
        return "ok"
    ''')
    osa(script)
    print(json.dumps({"ok": True}, ensure_ascii=False))


def ppt_set_text(slide: int, shape_name: str, text: str):
    tf = text_from_file(text)
    script = ppt_script(f'''
        set vSlide to slide {slide} of active presentation
        set vSrc to do shell script "cat " & quoted form of "{esc(tf)}"
        repeat with vJ from 1 to (count of shapes of vSlide)
            set vShape to shape vJ of vSlide
            if name of vShape is "{esc(shape_name)}" then
                set content of text range of text frame of vShape to vSrc
                return "ok"
            end if
        end repeat
        error "shape not found"
    ''')
    osa(script)
    print(json.dumps({"ok": True}, ensure_ascii=False))


def ppt_add_connector(slide: int, a: str, b: str, site_a: int = 3, site_b: int = 1):
    script = ppt_script(f'''
        set vSlide to slide {slide} of active presentation
        set vSh1 to missing value
        set vSh2 to missing value
        repeat with vJ from 1 to (count of shapes of vSlide)
            set vShape to shape vJ of vSlide
            if name of vShape is "{esc(a)}" then set vSh1 to vShape
            if name of vShape is "{esc(b)}" then set vSh2 to vShape
        end repeat
        if vSh1 is missing value or vSh2 is missing value then error "shape not found"
        tell vSlide
            set vConn to make new connector at end
        end tell
        begin connect vConn connected shape vSh1 connection site {site_a}
        end connect vConn connected shape vSh2 connection site {site_b}
        set end arrowhead style of line format of vConn to triangle arrowhead
        return "ok"
    ''')
    osa(script)
    print(json.dumps({"ok": True}, ensure_ascii=False))


def ppt_export_pdf(path: str):
    script = ppt_script(f'''
        set vPres to active presentation
        print out vPres print to file "{esc(path)}" showDialog false
        return "ok"
    ''')
    osa(script)
    print(json.dumps({"ok": True, "pdf": path}, ensure_ascii=False))


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)

    sub.add_parser("word-info")
    p = sub.add_parser("word-read"); p.add_argument("--limit", type=int, default=200)
    p = sub.add_parser("word-append"); p.add_argument("text"); p.add_argument("--style", default=None)
    p = sub.add_parser("word-equation"); p.add_argument("linear")
    sub.add_parser("word-save")
    p = sub.add_parser("word-export-pdf"); p.add_argument("path")

    sub.add_parser("ppt-info")
    sub.add_parser("ppt-read")
    p = sub.add_parser("ppt-add-slide"); p.add_argument("--layout", default="blank")
    p = sub.add_parser("ppt-add-shape")
    p.add_argument("slide", type=int); p.add_argument("shape")
    p.add_argument("left", type=float); p.add_argument("top", type=float)
    p.add_argument("width", type=float); p.add_argument("height", type=float)
    p = sub.add_parser("ppt-set-text")
    p.add_argument("slide", type=int); p.add_argument("name"); p.add_argument("text")
    p = sub.add_parser("ppt-add-connector")
    p.add_argument("slide", type=int); p.add_argument("a"); p.add_argument("b")
    p.add_argument("--site-a", type=int, default=3); p.add_argument("--site-b", type=int, default=1)
    p = sub.add_parser("ppt-export-pdf"); p.add_argument("path")

    args = ap.parse_args()
    try:
        if args.cmd == "word-info": word_info()
        elif args.cmd == "word-read": word_read(args.limit)
        elif args.cmd == "word-append": word_append(args.text, args.style)
        elif args.cmd == "word-equation": word_add_equation(args.linear)
        elif args.cmd == "word-save": word_save()
        elif args.cmd == "word-export-pdf": word_export_pdf(args.path)
        elif args.cmd == "ppt-info": ppt_info()
        elif args.cmd == "ppt-read": ppt_read()
        elif args.cmd == "ppt-add-slide": ppt_add_slide(args.layout)
        elif args.cmd == "ppt-add-shape": ppt_add_shape(args.slide, args.shape, args.left, args.top, args.width, args.height)
        elif args.cmd == "ppt-set-text": ppt_set_text(args.slide, args.name, args.text)
        elif args.cmd == "ppt-add-connector": ppt_add_connector(args.slide, args.a, args.b, args.site_a, args.site_b)
        elif args.cmd == "ppt-export-pdf": ppt_export_pdf(args.path)
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)}, ensure_ascii=False))
        sys.exit(1)


if __name__ == "__main__":
    main()
