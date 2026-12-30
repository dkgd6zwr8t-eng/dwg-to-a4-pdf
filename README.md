# dwg-to-a4-pdf

把 AutoCAD DWG / CAD 图纸按图框逐页导出为 A4 分页 PDF：每个图框一页，纸张横向/纵向按框形自动匹配，成品输出到源 DWG 同目录，文件名在原图纸名后加 `_A4分页` 后缀。

适用于竣工图、施工图、通信线路图、光缆路由图等一批 CAD 图纸的送审出图。

## 功能特性

- 自动勘察模型空间图框（闭合多段线 + 大块参照），聚类去重、剔除整图超大外框。
- 每个图框出一页 A4，横向（297×210mm）/纵向（210×297mm）按框宽高自动匹配。
- 两种出图路线：窗口裁剪（首选）；窗口模式失效时，改为视图定位 + 打印当前视图（兜底）。
- 出图后轮询文件大小稳定再判成功，单页失败自动重试。
- 质检预览：渲染每页 PNG 并输出纸张尺寸、图元数、文本量元数据。
- 按页序合并成品到源目录，命名 `原名_A4分页.pdf`。

## 目录结构

```
dwg-to-a4-pdf/
├── SKILL.md                  # 技能元数据与工作流（Agent 加载入口）
├── README.md
├── .gitignore
├── scripts/
│   ├── common.ps1            # 引擎/设备/纸张解析、只读打开与源图保护
│   ├── inspect_dwg.ps1       # 勘察图框包围盒
│   ├── plot_dwg.ps1          # 按计划 JSON 逐框出图
│   ├── preview_pdf.py        # 渲染预览与质检元数据
│   └── merge_pdf.py          # 合并成品到源目录
└── references/
    └── troubleshooting.md     # COM 重试、空白/串框判别、排错要点
```

## 环境要求

- Windows + 兼容 COM 接口的 CAD：原厂 AutoCAD、中望 ZWCAD、浩辰 GstarCAD 等。脚本自动探测 ProgId（`AutoCAD.Application` → `ZWCAD.Application` → `GstarCAD.Application`），也可用 `-CadProgId` 显式指定。
- PDF 输出设备默认 `DWG To PDF.pc3`，缺失时按 PDF 关键词回退，也可用 `-PdfDevice` 指定。
- 后处理 Python 依赖 `pymupdf`（`import fitz`）。
- 脚本以 PowerShell / Python 编写；Mac/Linux、网页/手机版、纯看图器无 COM 接口，无法运行。

## 安装与复用

### 获取代码

```bash
git clone https://github.com/dkgd6zwr8t-eng/dwg-to-a4-pdf.git
```

也可在仓库页面直接 Download ZIP。

### 作为 Agent 技能安装

把整个 `dwg-to-a4-pdf/` 文件夹放入本机技能目录 `.user_skills/`，重新加载后由 Agent 按 `SKILL.md` 的描述自动识别触发（图纸转 PDF、按图框分页等说法）。

### 作为脚本手动使用

克隆后按下面「用法」四步执行。出图脚本为 PowerShell，仅限 Windows + AutoCAD 环境。

### 环境差异注意

- 出图依赖 Windows + CAD COM，Linux / macOS、网页/手机版、纯看图器无法运行 `.ps1` 出图部分。
- Python 后处理：`pip install pymupdf`。
- 中间目录默认 `C:\cadout4\`，可通过 `plot_dwg.ps1 -BaseDir` 改到本机路径。
- 换 CAD 后连不上引擎：确认其 COM ProgId，用 `-CadProgId` 指定；PDF 设备或纸张名错配时用 `-PdfDevice` 指定，日志 `device=` / `media=` 字段可核对。

## 用法

### 1. 勘察图框

```powershell
powershell -File scripts/inspect_dwg.ps1 -Dwg "<源DWG绝对路径>" -OutJson "<frame.json>"
# 非 AutoCAD 引擎：-CadProgId "ZWCAD.Application"
```

### 2. 构造计划 JSON

按勘察结果填每个图框的窗口（ll/ur）与方向（land），结构见 `SKILL.md` 示例。

### 3. 逐框出图

```powershell
powershell -File scripts/plot_dwg.ps1 -PlanJson "<plan.json>"
# 可选：-CadProgId "ZWCAD.Application" -PdfDevice "<PDF设备名>"
```

中间产物默认落在 `C:\cadout4\<out>\pageN.pdf`，日志记录实际命中的引擎、设备与纸张。

### 4. 质检与合并

```bash
python scripts/preview_pdf.py "<中间PDF目录>" "<预览输出目录>"
python scripts/merge_pdf.py "<中间PDF目录>" "<源DWG绝对路径>"
```

成品写入源 DWG 同目录：`原名_A4分页.pdf`。

## 出图路线

- **window（首选）**：`SetWindowToPlot` 设窗口 → `PlotType=4`。
- **display（兜底）**：窗口裁剪被忽略（整页空白或多框挤一页）时，先 `SendCommand` 执行 `._ZOOM W llx,lly urx,ury` 定位视图，再用 `PlotType=0` 打印当前视图。

## 说明

- 不修改源 DWG；原图自带的空白框按框出页。
- 详细排错、COM 注意事项见 `references/troubleshooting.md`。
