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
│   ├── inspect_dwg.ps1       # 勘察图框包围盒
│   ├── plot_dwg.ps1          # 按计划 JSON 逐框出图
│   ├── preview_pdf.py        # 渲染预览与质检元数据
│   └── merge_pdf.py          # 合并成品到源目录
└── references/
    └── troubleshooting.md     # COM 重试、空白/串框判别、排错要点
```

## 环境要求

- Windows + AutoCAD（验证版本 2026，ProgID `AutoCAD.Application`），通过 COM 驱动。
- PDF 输出设备：`DWG To PDF.pc3`。
- 后处理 Python 依赖 `pymupdf`（`import fitz`）。
- 脚本以 PowerShell / Python 编写。

## 用法

### 1. 勘察图框

```powershell
powershell -File scripts/inspect_dwg.ps1 -Dwg "<源DWG绝对路径>" -OutJson "<frame.json>"
```

### 2. 构造计划 JSON

按勘察结果填每个图框的窗口（ll/ur）与方向（land），结构见 `SKILL.md` 示例。

### 3. 逐框出图

```powershell
powershell -File scripts/plot_dwg.ps1 -PlanJson "<plan.json>"
```

中间产物默认落在 `C:\cadout4\<out>\pageN.pdf`。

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
