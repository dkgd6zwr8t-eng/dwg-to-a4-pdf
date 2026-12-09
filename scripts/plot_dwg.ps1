param(
  [Parameter(Mandatory=$true)][string]$PlanJson,
  [string]$BaseDir="C:\cadout4"
)
$ErrorActionPreference="Continue"

# 按计划逐框出图。计划 JSON：
# [ { "dwg": "...dwg", "out": "gq", "route": "window"|"display",
#     "windows": [ {"ll":[x,y],"ur":[x,y],"land":true} ] } ]
# route=window : 窗口裁剪(PlotType=4)，常规首选。
# route=display: 窗口模式空白/串框时，先 ZOOM W 定位再打印当前视图(PlotType=0)。

$plan=Get-Content $PlanJson -Raw -Encoding UTF8 | ConvertFrom-Json
$log=New-Object System.Collections.ArrayList
function L($m){$log.Add((Get-Date -Format HH:mm:ss)+" "+$m)|Out-Null}

$MEDIA_L="ISO_full_bleed_A4_(297.00_x_210.00_MM)"
$MEDIA_P="ISO_full_bleed_A4_(210.00_x_297.00_MM)"

$acad=$null
for($c=1;$c -le 20 -and $null -eq $acad;$c++){
  try{$acad=[Runtime.InteropServices.Marshal]::GetActiveObject("AutoCAD.Application")}catch{}
  if($null -eq $acad){try{$acad=New-Object -ComObject AutoCAD.Application}catch{$acad=$null}}
  if($null -ne $acad){try{[void]$acad.Documents.Count}catch{$acad=$null;Start-Sleep 3}}
}
if($null -eq $acad){"ERROR: cannot start AutoCAD";exit 1}
Start-Sleep 2
try{$acad.Visible=$false}catch{}

foreach($p in $plan){
  $dwg=$p.dwg
  if(-not (Test-Path -LiteralPath $dwg)){L("MISSING $dwg");continue}
  $outdir=Join-Path $BaseDir $p.out
  New-Item -ItemType Directory -Force -Path $outdir | Out-Null

  $doc=$null;$opened=$false
  foreach($d in $acad.Documents){if($d.FullName -eq $dwg){$doc=$d;break}}
  if($null -eq $doc){
    for($i=0;$i -lt 10;$i++){try{$doc=$acad.Documents.Open($dwg,$false);$opened=$true;break}catch{Start-Sleep 4}}
  }
  Start-Sleep 2
  if($null -eq $doc){L("NO DOC $($p.out)");continue}
  try{$doc.Plot.QuietErrorMode=$true}catch{}
  $lay=$doc.Layouts.Item("Model")
  try{$doc.ActiveLayout=$lay}catch{}

  $idx=0
  foreach($w in $p.windows){
    $idx++
    $pdf=Join-Path $outdir ("page{0}.pdf" -f $idx)
    if(Test-Path $pdf){Remove-Item $pdf -Force}
    $media=if($w.land){$MEDIA_L}else{$MEDIA_P}
    $route=if($p.route){$p.route}else{"window"}
    $ok=$false
    for($try=1;$try -le 3 -and -not $ok;$try++){
      Start-Sleep 4
      try{
        try{$lay.RefreshPlotDeviceInfo()}catch{}
        try{$lay.ConfigName="DWG To PDF.pc3"}catch{}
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
        L("$($p.out) p${idx} t${try} route=$route len=$last")
      }catch{L("RETRY p${idx}t${try}:$_");Start-Sleep 6}
    }
  }
  if($opened){$doc.Close($false)}
}
$log | Out-File (Join-Path $BaseDir "plot_log.txt") -Encoding utf8
"DONE"
