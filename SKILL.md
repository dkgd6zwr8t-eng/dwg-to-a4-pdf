---
name: dwg-to-a4-pdf
description: 把 AutoCAD DWG/CAD 图纸按图框逐页导出为 A4 分页 PDF，每个图框一页、纸张横向/纵向按框形自动匹配，成品输出到源 DWG 同目录，文件名在原图纸名后加 _A4分页 后缀。当用户要求把 DWG/竣工图/施工图/通信线路图/光缆路由图转成 PDF、按图框分页打印、导出可打印图纸 PDF，或对一批 CAD 图纸做送审出图时使用。
---

# DWG → A4 分页 PDF

## 环境前提

- 本机装有兼容 COM 接口的 CAD（AutoCAD 或同接口的国产 CAD，ProgID `AutoCAD.Application`）；脚本通过 COM 驱动，不装额外 CAD 插件。先读 `Application.Version` 确认引擎能力。
- PDF 输出设备：`DWG To PDF.pc3`。
- A4 纸张名**不在脚本内硬编码家族**，出图时由 `Resolve-A4Media` 从当前 CAD 实际可用的 `GetCanonicalMediaNames()` 里按 full_bleed → expand → ISO_A4 优先级选取，横/纵自动匹配。
- 注意：不同 CAD 的 A4 命名可能不同（`ISO_full_bleed_A4_*` 在旧版上不存在）；硬编码某个家族名会被静默回退到纵向，导致图框被塞进竖向纸、四周留白。
- 后处理用 Python，依赖 `pymupdf`（`import fitz`）。
- 脚本目录：`scripts/`（`common.ps1` 源图保护与纸张解析、`inspect_dwg.ps1`、`plot_dwg.ps1`、`preview_pdf.py`、`merge_pdf.py`）。

## 源图保护（不可破坏的红线）

- 源 DWG 一律**只读打开**（`Documents.Open(path, $true)`），脚本不调用 Save，任何异常退出/自动保存都不会回写磁盘。
- 读取版本头（AC1015/1018/1021/1024/1027/1032）仅作记录，不做硬性拦截；能否打开以当前 CAD 为准。打不开时按"版本过高/需另存格式"提示，不反复占用文件。
- 每个文档用 `try/finally` 关闭，结束后清理残留锁文件（`.dwk/.dwl/.dwl2`），避免下次打开提示占用/需要修复。
- 不要在出图中途强杀 CAD 进程；确需清理进程前先确认没有用户未保存图纸。

## 工作流

### 1. 勘察图框

```powershell
powershell -File scripts/inspect_dwg.ps1 -Dwg "<源DWG绝对路径>" -OutJson "<frame.json>"
```

输出模型空间中满足 `100×80` 阈值的闭合多段线框与大块参照的包围盒（ll/ur/w/h）。

### 2. 判读图框并构造计划 JSON

- 同一图框常有内外两条多段线（外框约 420×297、内框约 410×282），按中心容差 15 聚类去重，保留较大外框。
- 剔除整图超大外框（w 或 h > 1000）与单条小内框。
- 框宽 > 高用横向（`land: true`），否则纵向。
- 计划 JSON 存为 `plan.json`，结构：

```json
[
  {
    "dwg": "<源DWG绝对路径>",
    "out": "gq",
    "route": "window",
    "windows": [
      {"ll": [783.53, 719.67], "ur": [1175.53, 1000.47], "land": true}
    ]
  }
]
```

- `out`：中间 PDF 子目录名，成品合并后可删。
- `route`：`window`（默认，窗口裁剪）；窗口模式出空白/串框时改 `display`（ZOOM 定位 + 打印当前视图），见下。

### 3. 逐框出图

```powershell
powershell -File scripts/plot_dwg.ps1 -PlanJson "<plan.json>"
```

中间产物落在 `C:\cadout4\<out>\pageN.pdf`（可用 `-BaseDir` 改）。脚本对每页重试 3 次，并轮询文件大小稳定且 >5000 字节才判成功。

### 4. 质检与合并

渲染预览并看元数据（尺寸、横纵、图元数、文本量）：

```bash
python scripts/preview_pdf.py "<C:\cadout4\<out>>" "<预览输出目录>"
```

逐页目视确认：图框完整、标题栏/指北针/路由齐全、无邻框串入。确认后合并成品：

```bash
python scripts/merge_pdf.py "<C:\cadout4\<out>>" "<源DWG绝对路径>"
```

成品写入源 DWG 同目录：`<原名>_A4分页.pdf`。

## 两种出图路线

- **window（首选）**：`SetWindowToPlot` 设窗口 → `PlotType=4`。多数图纸正常。
- **display（兜底）**：个别图纸窗口裁剪被忽略，表现为整页空白或多框挤在一页。此时 `route` 改 `display`：脚本先 `SendCommand` 执行 `._ZOOM W llx,lly urx,ury ` 定位视图，再用 `PlotType=0` 打印当前视图。

## 质检口径

- 每页对应一个原图框；原图自带的空白框也按框出页，除非用户另有要求。
- 纸张应为 A4（横向 297×210mm / 纵向 210×297mm）；`drawings` 与 `text` 均非 0。
- 成品页数 = 计划窗口数；合并后复核页数与尺寸。

## 常见坑与排错

详见 `references/troubleshooting.md`：COM 忙重试、PlotToFile 必须单参数、窗口/类型被重载清掉、残留 acad 进程清理、空白与串框的判别路径等。
