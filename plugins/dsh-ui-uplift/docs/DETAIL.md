# 界面字号放大（dsh-ui-uplift）

把 DeepSeek Harness Web GUI 的**界面字号 token** 按固定比例放大，让侧栏、工具卡、按钮、设置页的文字与对话正文的观感更接近。

## 它改什么

页面 `:root` 上的 11 组界面字号 token（连同各自的 `-font-size` 与 `-line-height` 变体）：

| token | 原字号 / 行高 | ×1.35 |
| --- | --- | --- |
| `--dsw-font-xxxs-11`（+ strong） | 11 / 14 | 14.85 / 18.9 |
| `--dsw-font-xxs-12`（+ strong） | 12 / 18 | 16.2 / 24.3 |
| `--dsw-font-xs-13`（+ strong） | 13 / 20 | 17.55 / 27 |
| `--dsw-font-s-14`（+ strong） | 14 / 22 | 18.9 / 29.7 |
| `--dsw-font-base-16`（+ strong） | 16 / 24 | 21.6 / 32.4 |
| `--dsw-font-m-18` | 16 / 28 | 21.6 / 37.8 |
| `--dsw-font-l-20` | 20 / 28 | 27 / 37.8 |

比例常量 `--dsh-ui-uplift: 1.35` 写在 `client.js` 的 `const CSS` 里，`ui-uplift.css` 是同一份内容的逐字副本（运行时不加载它，仅供对照与审阅）。

## 它不改什么

- **对话正文**：仍由 `ui-theme` 的 `fontSize`（默认 14，上限 22）+ `dsh-fonttune` 的偏移决定。
- **对话里的代码块与终端面板**：仍由 `codeFontSize`、`terminalFontSize` 决定，本插件不碰。
- **页面缩放**：不写 `zoom`，不动 `body` 的 transform。
- **`--dsw-font-markdown-*` 系列**：属于对话正文，故意不缩放，避免与上面的设置叠加。

## 它额外强制改的：文档预览与 CodeMirror

这两处字号在组件/主题里写死，token 放大管不到，所以插件里有三条硬覆盖（`!important`），**它们不看设置里的字号**：

| 区域 | 选择器 | 生效字号 |
| --- | --- | --- |
| 右侧文档预览正文 | `[class*="documentPreview" i]`（含 `.markdown` / `textBody`） | 20px / 行高 1.7；`pre`、`code` 为 19.5px / 1.75 |
| 右侧文件面板编辑器（CodeMirror 6） | `.cm-editor .cm-content`、`.cm-editor .cm-line` | 18px / 行高 1.45 |
| CodeMirror 行号槽 | `.cm-editor .cm-gutters`、`.cm-editor .cm-lineNumbers .cm-gutterElement` | 15px / 行高 1.45 |

也就是说：**右侧文件编辑器里的字号会被固定成 18px，设置里的 `codeFontSize` 对它无效**——这是本插件的既有行为，与代码一致。

## 调整比例

比例写在 `client.js` 的 `const CSS` 里：`--dsh-ui-uplift: 1.35`（当前默认值）。改成 `1.1`（更保守）或 `1.5`（更激进）后重启 DSH 即可；改的时候 `ui-uplift.css` 里同一行也要一起改（那份是逐字副本，两份必须一致，`package.json` 的 `files` 已包含它）。

## 已知取舍

- 只放大字号与行高，**不放大容器与间距**，所以比例偏大时侧栏、按钮可能显得挤或出现换行；默认值 1.35 已经属于偏大的一档。
- 覆盖对象是上游 token，DSH 升级若重命名 token，需要同步更新本插件的列表。
- 与 `dsh-claude-style` 的「界面字号」（百分比，作用于它自己的界面文字）叠加生效，两者互不冲突。
