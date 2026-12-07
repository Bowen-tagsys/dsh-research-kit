---
name: office-native
description: 直接操作本机已打开的 Microsoft Word / PowerPoint 文档（AppleScript 原生对象模型），用于改文字、插段落、插入原生公式、添加幻灯片/形状/连接线。当用户要求"改我正打开的 Word/PPT""在文档里加一段/加一页/画连接线""插入公式"时使用。不用于生成新文件。
---

# 原生 Office 桥接（macOS）

操作**当前打开的**文档，走应用自己的对象模型：不写文件、不重排全文、不替换格式。
依赖：Microsoft Word / PowerPoint（Microsoft 365）已安装，且授予本进程“自动化”权限。

## 命令

脚本：`~/.dsh/skills/office-native/bridge.py`，所有输出为单行 JSON。

### Word

```bash
python3 bridge.py word-info                 # 文档名、路径、段落数
python3 bridge.py word-read [--limit 200]   # 逐段：序号、样式、文本
python3 bridge.py word-append "文本" [--style "正文"]
python3 bridge.py word-equation "x^2+y^2=z^2"   # 插入原生公式（线性写法）
python3 bridge.py word-save
```

- 追加段落时自动换行，新段落继承前一段落格式
- 公式：先用线性写法插入文本，再转成 Word 原生公式对象（可编辑，不是图片/文本）
- 公式段落会被单独转换，不影响其他段落

### PowerPoint

```bash
python3 bridge.py ppt-info
python3 bridge.py ppt-read                  # 每页的形状：名称、位置、尺寸、文本
python3 bridge.py ppt-add-slide --layout blank
python3 bridge.py ppt-add-shape 2 "rounded rectangle" 80 120 180 80
python3 bridge.py ppt-set-text 2 "Shape_3" "文本"
python3 bridge.py ppt-add-connector 2 Shape_3 Shape_4 --site-a 3 --site-b 1
python3 bridge.py ppt-export-pdf /path/out.pdf
```

- 形状与连接线都是 PowerPoint 原生对象；箭头用 `triangle arrowhead`
- 连接线端点绑定形状，移动形状时线会跟随
- 写完立刻读可能读到旧状态，PowerPoint 有轻微延迟，建议 sleep 1 秒再读

## 安全规则

- **修改前先确认目标文档**：`word-info` / `ppt-info` 看名字，不要改错窗口
- Word 支持整批撤销；**PowerPoint 没有撤销栈**，批量改之前先另存一份备份
- 不重排全文、不替换整段：只做增量编辑
- 公式/图片/连接线是整体对象，只移动或整段删除，不做字符串级替换

## 已知限制

- `word-read` 的样式字段目前返回 `missing value`（AppleScript 取不到段落样式名），格式继承靠 Word 自身行为
- `word-export-pdf` 用 `print out` 未生成文件，导出方案待修
- `ppt-export-pdf` 尚未验证
- PPT 读取偶尔少一两个形状（异步提交），重读一次即可
