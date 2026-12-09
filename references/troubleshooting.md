# 排错与已验证要点

## 目录
- [COM 连接与重试](#com-连接与重试)
- [打印设置顺序（已验证）](#打印设置顺序已验证)
- [PlotType 枚举](#plottype-枚举)
- [PlotToFile 必须单参数](#plottofile-必须单参数)
- [空白 / 串框判别](#空白--串框判别)
- [图框聚类去重](#图框聚类去重)
- [残留进程清理](#残留进程清理)
- [勘察排查维度](#勘察排查维度)
- [约束](#约束)

## COM 连接与重试

- 优先 `[Runtime.InteropServices.Marshal]::GetActiveObject("AutoCAD.Application")`，失败再 `New-Object -ComObject AutoCAD.Application`；连上后先 `[void]$acad.Documents.Count` 探活，忙则等 3s 重试，最多 20 次。
- 典型忙错 `RPC_E_CALL_REJECTED (0x80010001)`：循环重试即可。
- 连续打印第二个起偶发 COM 忙 HRESULT：每页前 `Sleep 4`，失败重试最多 3 次、间隔 6s。
- 打印后轮询文件两次大小稳定且 >5000 字节再关闭文档；避免文档被中途占用。

## 打印设置顺序（已验证）

顺序不能乱：

1. `RefreshPlotDeviceInfo()`
2. `ConfigName = "DWG To PDF.pc3"`
3. `CanonicalMediaName`（横/纵 A4 满幅名）
4. `CenterPlot = $true`
5. 窗口：`SetWindowToPlot(ll, ur)` 在前，`PlotType = 4` 在后
6. `UseStandardScale = $true`、`StandardScale = 0`
7. `PlotRotation = 0`

窗口是否生效可用 `GetWindowToPlot([ref]$ll,[ref]$ur)` 回读核对。

## PlotType 枚举

| 值 | 枚举 | 含义 |
|---|---|---|
| 0 | acDisplay | 当前视图 |
| 1 | acExtents | 图形范围 |
| 2 | acLimits | 图形界限 |
| 3 | acView | 命名视图 |
| 4 | acWindow | 窗口裁剪 |
| 5 | acLayout | 布局 |

## PlotToFile 必须单参数

`PlotToFile($pdf)` 只传 PDF 路径；**不要**再传设备名。带第二个设备名参数会重载页面设置，清掉已设的窗口与 PlotType，导致整图串到一页或窗口被忽略。

## 空白 / 串框判别

1. 先在 CAD 界面 `ZoomExtents` 截图，确认图形正常可见（路由、标题栏、指北针齐全）。
2. 界面可见但打印：
   - **整页空白**（PDF 体积恒为 ~2.7KB、drawings=0）→ 窗口/范围裁剪未生效。
   - **多框挤在一页** → 窗口被忽略。
3. 判别对照：临时用 `PlotType=0 (acDisplay)` 打印当前视图。若有内容，即窗口模式在该图失效，计划 `route` 改 `display`。
4. display 路线：`SendCommand` 执行 `._ZOOM W llx,lly urx,ury `，等视图更新后 `PlotType=0` 出图。注意不存在 `ZoomWindow` 这样的 COM 方法名，视图定位一律走 `SendCommand`。

## 图框聚类去重

- 同一图框常有内外两条闭合多段线（外框约 420×297、内框约 410×282）。
- 按框中心容差 15 聚类，同组保留宽度较大的外框。
- 剔除整图超大外框（w 或 h > 1000）与单条小内框（如 339×169）。
- 框宽 > 高用横向 A4，否则纵向。

## 残留进程清理

- 多次 COM 启停会堆积 `acad.exe`，导致忙、重试卡顿。
- 清理：`C:\Windows\System32\taskkill.exe /F /IM acad.exe /T`；部分进程杀不掉属正常，不影响重连。
- 强杀前留意用户是否在 CAD 里有未保存的工作。

## 勘察排查维度

遇到空白图，按这些维度枚举核对（脚本可按需扩展）：

- 实体类型：`AcDbPolyline`、`AcDbLine`、`AcDbText`、`AcDbMText`、`AcDbBlockReference`、`AcDbHatch`、`AcDbCircle`、`AcDbArc`；确认有无代理对象。
- 图层：全部 `On=True`、`Freeze=False`；图层颜色。
- 颜色：实体 `entColor=0/256` 表示随层，层色 7 为黑；打印样式表异常可临时换 `monochrome.ctb` 对照，但通常不是根因。
- UCS：`UCSORG=0,0,0`、`WORLDUCS=1`、`UCSXDIR=1,0,0` 即世界坐标系。
- 外部参照：确认无缺失 Xref。
- 活动文档：`$acad.ActiveDocument=$doc` 后回读文档名核对，避免打错文档。

## 约束

- 不修改源 DWG；不做字体替换等落盘改动。
- 成品放源 DWG 同目录，命名 `<原名>_A4分页.pdf`。
- 原图自带的空白框按框出页；如用户要求剔除空页，合并前删掉对应中间 PDF。
