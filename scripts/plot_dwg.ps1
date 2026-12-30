param(
  [Parameter(Mandatory=$true)][string]$PlanJson,
  [string]$BaseDir="C:\cadout4",
  [string]$CadProgId="",
  [string]$PdfDevice=""
)
$ErrorActionPreference="Continue"
. (Join-Path $PSScriptRoot "common.ps1")

# 按计划逐框出图。计划 JSON：
# [ { "dwg": "...dwg", "out": "gq", "route": "window"|"display",
#     "windows": [ {"ll":[x,y],"ur":[x,y],"land":true} ] } ]
# route=window : 窗口裁剪(PlotType=4)，常规首选。
# route=display: 窗口模式空白/串框时，先 ZOOM W 定位再打印当前视图(PlotType=0)。
#
# 可选参数：
# -CadProgId  指定 CAD COM ProgId（默认自动探测 AutoCAD / ZWCAD / GstarCAD）。
# -PdfDevice  指定 PDF 出图设备名（默认 DWG To PDF.pc3，缺失时按 PDF 关键词回退）。

$plan=Get-Content $PlanJson -Raw -Encoding UTF8 | ConvertFrom-Json
$log=New-Object System.Collections.ArrayList
function L($m){$log.Add((Get-Date -Format HH:mm:ss)+" "+$m)|Out-Null}

# 启动/连接 CAD 引擎（ProgId 可配置）。
$engine=Connect-CadEngine $CadProgId
$acad=$engine.Acad
if($null -eq $acad){"ERROR: cannot start CAD engine (tried: $($script:CadProgIds -join ', '))";exit 1}
L("engine=$($engine.ProgId)")
Start-Sleep 2
try{$acad.Visible=$false}catch{}

foreach($p in $plan){
  $dwg=$p.dwg
  if(-not (Test-Path -LiteralPath $dwg)){L("MISSING $dwg");continue}
  $outdir=Join-Path $BaseDir $p.out
  New-Item -ItemType Directory -Force -Path $outdir | Out-Null

  $dwgVer=Get-DwgVersion $dwg
  $doc=$null;$opened=$false
  $openedRes=Open-DwgReadOnly $acad $dwg
  $doc=$openedRes.Doc; $opened=$openedRes.Opened
  Start-Sleep 2
  if($null -eq $doc){L("NO DOC $($p.out)");continue}
  try{
  try{$doc.Plot.QuietErrorMode=$true}catch{}
  $lay=$doc.Layouts.Item("Model")
  try{$doc.ActiveLayout=$lay}catch{}

  $idx=0
  foreach($w in $p.windows){
    $idx++
    $pdf=Join-Path $outdir ("page{0}.pdf" -f $idx)
    if(Test-Path $pdf){Remove-Item $pdf -Force}
    $route=if($p.route){$p.route}else{"window"}
    $ok=$false
    for($try=1;$try -le 3 -and -not $ok;$try++){
      Start-Sleep 4
      try{
        try{$lay.RefreshPlotDeviceInfo()}catch{}
        $device=Resolve-PdfDevice $lay $(if($PdfDevice){$PdfDevice}else{"DWG To PDF.pc3"})
        try{$lay.ConfigName=$device}catch{L("device p${idx}t${try}:$_")}
        try{$lay.RefreshPlotDeviceInfo()}catch{}
        $media=Resolve-A4Media $lay ([bool]$w.land)
        if($media -eq ""){L("media p${idx}t${try}: no A4 match")}
        try{$lay.CanonicalMediaName=$media}catch{L("media p${idx}t${try}:$_")}
        try{$lay.CenterPlot=$true}catch{}
        if($route -eq "display"){
          $cmd=('._ZOOM W {0},{1} {2},{3} ' -f $w.ll[0],$w.ll[1],$w.ur[0],$w.ur[1])
          try{$doc.SendCommand($cmd)}catch{L("zoom p${idx}:$_")}
          Start-Sleep 3
          try{$lay.PlotType=0}catch{}
        } else {
          try{$lay.SetWindowToPlot([double[]]$w.ll,[double[]]$w.ur)}catch{L("win p${idx}:$_")}
          try{$lay.PlotType=4}catch{L("pt p${idx}:$_")}
        }
        try{$lay.UseStandardScale=$true}catch{}
        try{$lay.StandardScale=0}catch{}
        try{$lay.PlotRotation=0}catch{}
        # 关键：PlotToFile 只传 PDF 路径，不带设备名；否则会重载页面设置清掉窗口/类型。
        try{$doc.Plot.PlotToFile($pdf)}catch{L("plot p${idx}t${try}:$_");Start-Sleep 6;continue}
        $last=-1;$stable=0
        for($k=0;$k -lt 45;$k++){
          Start-Sleep 2
          if(Test-Path $pdf){
            $len=(Get-Item $pdf).Length
            if($len -eq $last){$stable++}else{$stable=0}
            $last=$len
            if($stable -ge 2 -and $len -gt 5000){$ok=$true;break}
          }
        }
        L("$($p.out) p${idx} t${try} route=$route device=$device media=$media len=$last")
      }catch{L("RETRY p${idx}t${try}:$_");Start-Sleep 6}
    }
  }
  } finally {
    Close-Dwg $doc $opened $dwg
  }
}
$log | Out-File (Join-Path $BaseDir "plot_log.txt") -Encoding utf8
"DONE"
