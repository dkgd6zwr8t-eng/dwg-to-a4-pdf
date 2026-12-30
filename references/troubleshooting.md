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

- 引擎由 `Connect-CadEngine` 启动：候选 ProgId 顺序 `AutoCAD.Application` → `ZWCAD.Application` → `GstarCAD.Application`；`-CadProgId` 指定后只尝试该名。每个候选先 `GetActiveObject` 复用已开进程，失败再 `New-Object -ComObject`；连上后先 `[void]$acad.Documents.Count` 探活，忙则等 3s 重试。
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

## 源图打不开 / 被占用（根因与对策）

实测：转换前后源 DWG 与干净备份 MD5 一致时，说明磁盘文件未被改写；真正会导致原图打不开或占用的风险点如下。

1. **读写方式打开**：`Open(path, $false)` 会把图纸在内存中标为已修改；一旦自动保存、进程被强杀或异常退出，可能把旧引擎内存库回写磁盘，覆盖新格式 DWG。对策：一律只读打开 `Open(path, $true)`（`common.ps1` 的 `Open-DwgReadOnly`）。
2. **异常路径漏关文档**：COM 报错后文档未关闭，锁文件残留，下次打开提示"文件被占用/需要修复"。对策：`try/finally` 关闭（`Close-Dwg`），结束后清理 `.dwk/.dwl/.dwl2` 残留。
3. **版本与当前 CAD 不匹配**：版本头为 AC1024/1027/1032 而当前引擎较旧时打不开；脚本只读版本头记录，不做硬性拦截。打不开时先确认当前 CAD 版本，必要时让对方另存为当前引擎能识别的格式，不要反复重试占用文件。
4. **强杀 CAD 进程**：批量结束后不要直接 `taskkill /F` 杀 CAD；先确认没有未保存图纸，正常关闭文档后再清理。

## 纸张名在旧版 CAD 被静默回退

- 现象：图框是横向，成品却全是 210×297 竖向纸，内容缩在中间、四周大片留白。
- 根因：不同 CAD 提供的 A4 纸张家族不同（`ISO_A4` / `ISO_expand_A4` / `ISO_full_bleed_A4`），硬编码某一家族名时，赋值报错被吞掉，设备回退到默认纵向 A4。
- 对策：`Resolve-A4Media` 先取 `GetCanonicalMediaNames()` 实际列表，按 full_bleed → expand → ISO_A4 优先级匹配横/纵，第二轮再按 A4 + 尺寸数字兜底；换 CAD 后若仍回退，先列出可用纸张名核对。

## 换 CAD（中望 / 浩辰等）适配

1. **连不上引擎**：先确认该 CAD 注册的 COM ProgId（注册表 `HKCR` 下 `*.Application` 项，或安装目录 COM 说明）；用 `-CadProgId "<ProgId>"` 指定，不要只靠自动探测。
2. **PDF 设备名不同**：`Resolve-PdfDevice` 先精确匹配默认 `DWG To PDF.pc3`，不在列表时按 `DWG To PDF` / `PDF` 关键词回退；仍错配就用 `-PdfDevice "<设备名>"` 指定。日志里 `device=` 字段可核对实际命中的设备。
3. **纸张名本地化/家族不同**：`Resolve-A4Media` 已做归一化匹配（小写、去非字母数字），不依赖空格/下划线/乘号/单位写法；若日志出现 `no A4 match`，导出 `GetCanonicalMediaNames()` 全量列表，人工确认 A4 横/纵项名后补进匹配规则。
4. **API 差异**：`ModelSpace`、`GetBoundingBox`、`SetWindowToPlot`、`PlotToFile`、`SendCommand` 等接口若在国产 CAD 上改名或缺方法，对应 `try/catch` 会记日志；缺方法的接口需按该 CAD 的 COM 文档单独调整。
5. **不支持的环境**：Mac/Linux、网页/手机版、纯看图器无 COM 接口；图纸格式（如 AC1032）高于当前引擎版本时，先另存为低版本 DWG。
