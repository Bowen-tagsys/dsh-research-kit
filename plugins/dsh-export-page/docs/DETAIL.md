# 单轮对话导出（dsh-export-page）

在每条回复的**消息动作条**上加一个「导出本轮」按钮，把这一轮（你的消息 + 回复 + 其中已渲染的卡片）导出成一个自包含 HTML 文件。
同时通过 profile patch 关闭了 `ui-message-feedback`，把 👍 / 👎 两个按钮从动作条上拿掉。

## 三个关键实现点

| 需求 | 做法 |
| --- | --- |
| 按钮要长在动作条里 | 注册进官方插槽 `conversation.chat.assistant-actions`（与 copy、feedback 同一行），`order: 5` 排在 feedback（10）前面 |
| 只导出一轮 | 每轮尾部带 `data-turn-tail` 标记；从按钮往上找到它，再向前收集兄弟节点直到上一个 `data-turn-tail`，就是本轮范围 |
| 图文一起走 | 卡片是 `sandbox="allow-scripts …"` 的 iframe，父子跨文档读不到内容；但 `<iframe srcdoc>` 的源码保存在 `srcdoc` 属性上，克隆节点即可复制。`visual_render` 卡片依赖本地 `/dsh-visual-reply/echarts.min.js`，导出前 fetch 并内联（同一卡片里多处引用会全部替换），离线也能画图 |

## 离线依赖：图表脚本与图标 sprite

导出结果要能双击离线打开，有两处外部依赖需要在导出时补齐：

**1. 图表脚本（可选，缺失时自动降级）**

卡片里的 `<script src="…echarts…">` 会被替换成内联的 `echarts.min.js` 源码。这份源码由 **`dsh-visual-reply` 插件**提供，路径固定为 `/dsh-visual-reply/echarts.min.js`：

- 装了该插件 → 导出前 fetch 到脚本，内联进卡片的 `srcdoc`，离线可交互画图；
- 没装该插件 → 该路径会被 SPA 兜底成 `index.html`（`200` + `content-type: text/html`）或直接 `404`。这两种情况都**不会内联**，导出的 HTML 保留原来的外链 `<script src>`，卡片在没有网络、没有该插件的环境里就只剩静态部分（自动降级，不会写出半截 HTML 或空脚本）；
- 失败结果**不写入缓存**：只有真正拿到非空 JS 才缓存，否则装上插件后当前页面也能立即重试成功，不必刷新。

**2. 宿主图标 sprite（自动带入）**

动作条上的图标是 `<svg><use href="#download-outline"/></svg>` 形式，字形定义在宿主文档的 `<body data-dsh-icon-sprite>` 里（一组 `<symbol>`）。导出时会把这份 sprite 整块克隆、强制保持隐藏（`position:absolute;width:0;height:0;overflow:hidden`）后放到导出 `<body>` 顶部，所以离线打开时「导出本轮」等图标仍能正常显示；宿主没有该属性时导出照常进行，只是图标退化为描边兜底图形。

## 关闭点赞/点踩

`cordis.patch.yml` 里：

```yaml
- id: ui-message-feedback
  disabled: true
```

该行对应 shipped 包 `@deepseek-ai/dsh-client-ui-message-feedback`，就是渲染 👍/👎 的那一半。
宿主侧的 `@deepseek-ai/dsh-message-feedback`（行 id `message-feedback`，负责遥测上报）没有 UI，保持启用即可；若也想一起关，加一条 `- id: message-feedback` + `disabled: true`。

**这是本插件的副作用**：插件描述（`locale/zh.json`、`locale/en.json` 的 `description`）里已写明「启用后消息动作条上的 👍/👎 反馈按钮会一并消失」，安装前请知悉；只想要导出按钮、不想动反馈按钮的话，把 `cordis.patch.yml` 里那三行 patch 删掉即可，导出功能本身不依赖它。

## 使用

1. 重启 DSH（客户端插件 + patch 都要重新装载一次）；
2. 鼠标悬停到某条回复的动作行，点「导出本轮」；
3. 下载 `dsh-turn-<时间戳>.html`，双击离线查看；
4. 控制台会打印 `[dsh-export-page] { bytes, cards, inlined }`，其中 `bytes` 是按 UTF-8 字节数（`TextEncoder`）统计的文件体积。

## 边界

- 只导出**已渲染**的内容：折叠未展开、尚未生成的部分不在文件里。
- 工具卡里的按钮会被一并克隆，但没有后端，点击无效。
- 卡片的内联 JS 依赖 `srcdoc` 原样复制；若某天卡片改用 `src` 外链而非 `srcdoc`，导出会退化为占位。
- 若动作条结构与 `data-turn-tail` 在版本升级后变动，按钮会提示「导出失败」，控制台给出原因。
- 未安装 `dsh-visual-reply` 时导出不会内联 echarts，图表卡片离线只剩静态 DOM；此时导出仍会成功，`inlined` 为 0。
