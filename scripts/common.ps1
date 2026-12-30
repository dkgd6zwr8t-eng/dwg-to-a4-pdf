# 源图保护：只读打开、安全关闭与锁残留清理；CAD 引擎、PDF 设备与 A4 纸张名按当前 CAD 实际能力解析。

# 已知 CAD COM ProgID 候选顺序：原厂 AutoCAD / 中望 ZWCAD / 浩辰 GstarCAD。
$script:CadProgIds = @("AutoCAD.Application","ZWCAD.Application","GstarCAD.Application")

# 读取 DWG 版本头（AC1015=2000, AC1018=2004, AC1021=2007, AC1024=2010,
# AC1027=2013, AC1032=2018 及以后）。
function Get-DwgVersion {
  param([string]$Path)
  try {
    $fs=[IO.File]::OpenRead($Path)
    $b=New-Object byte[] 6
    [void]$fs.Read($b,0,6); $fs.Close()
    return [Text.Encoding]::ASCII.GetString($b)
  } catch { return "" }
}

# 启动/连接 CAD 引擎。ProgId 显式指定时只尝试它；未指定时按候选顺序自动探测。
# 返回 pscustomobject @{ Acad=引擎对象; ProgId=实际命中的 ProgId }。
function Connect-CadEngine {
  param([string]$ProgId="")
  $progIds = if($ProgId){ @($ProgId) } else { $script:CadProgIds }
  foreach($pid_ in $progIds){
    for($c=1;$c -le 5;$c++){
      $acad=$null
      try{ $acad=[Runtime.InteropServices.Marshal]::GetActiveObject($pid_) }catch{}
      if($null -eq $acad){ try{ $acad=New-Object -ComObject $pid_ }catch{ $acad=$null } }
      if($null -ne $acad){
        try{
          [void]$acad.Documents.Count
          return [pscustomobject]@{ Acad=$acad; ProgId=$pid_ }
        } catch { $acad=$null; Start-Sleep 3 }
      } else { break }
    }
  }
  return [pscustomobject]@{ Acad=$null; ProgId="" }
}

# 只读打开源图。ReadOnly=$true：禁用保存，自动保存/异常退出都不会回写磁盘。
function Open-DwgReadOnly {
  param($Acad,[string]$Path)
  $doc=$null; $opened=$false
  foreach($d in $Acad.Documents){ if($d.FullName -eq $Path){ $doc=$d; break } }
  if($null -eq $doc){
    for($i=0;$i -lt 10;$i++){
      try{ $doc=$Acad.Documents.Open($Path,$true); $opened=$true; break }
      catch{ Start-Sleep 4 }
    }
  }
  return [pscustomobject]@{ Doc=$doc; Opened=$opened }
}

# 关闭并清理可能残留的 AutoCAD 锁文件（.dwk/.dwl/.dwl2）。
function Close-Dwg {
  param($Doc,[bool]$Opened,[string]$Path)
  if($null -ne $Doc){
    try{ $Doc.Close($false) }catch{}
  }
  if($Opened -and $Path -ne ""){
    Start-Sleep -Milliseconds 400
    $dir=Split-Path $Path -Parent; $base=[IO.Path]::GetFileNameWithoutExtension($Path)
    foreach($ext in ".dwk",".dwl",".dwl2"){
      $lk=Join-Path $dir ($base+$ext)
      try{ if(Test-Path -LiteralPath $lk){ Remove-Item -LiteralPath $lk -Force } }catch{}
    }
  }
}

# 归一化纸张名：小写、去掉所有非字母数字，便于跨命名规则匹配（空格/下划线/×/单位差异）。
function ConvertTo-MediaKey {
  param([string]$Name)
  if($null -eq $Name){ return "" }
  return ($Name.ToLower() -replace '[^a-z0-9]','')
}

# 选取 PDF 出图设备。Preferred 命中优先；不在当前设备列表时，按 PDF 关键词回退到第一个可用 PDF 设备。
function Resolve-PdfDevice {
  param($Layout,[string]$Preferred="DWG To PDF.pc3")
  $names=@()
  try{ $names=@($Layout.GetPlotDeviceNames()) }catch{ return $Preferred }
  if($names.Count -eq 0){ return $Preferred }
  foreach($n in $names){ if($n -eq $Preferred){ return $n } }
  foreach($hint in @($Preferred,"DWG To PDF","PDF")){
    foreach($n in $names){ if($n.ToLower().Contains($hint.ToLower())){ return $n } }
  }
  return [string]$names[0]
}

# 从纸张名里提取毫米值（≥100 的数字，过滤掉 A4 里的 4），按出现顺序判断是否匹配目标尺寸的两个边（区分横/纵）。
function Test-MediaSize {
  param([string]$Name,[int[]]$Dims)
  $nz=[regex]::Matches($Name,'\d+') | ForEach-Object { [int]$_.Value } | Where-Object { $_ -ge 100 }
  if($nz.Count -lt 2){ return $false }
  return ($nz[0] -eq $Dims[0] -and $nz[1] -eq $Dims[1])
}

# 按当前 CAD 实际提供的纸张名解析 A4 纸张。
# 第一轮：按 full_bleed（满幅）→ expand（扩展）→ iso_a4（标准可打印区）优先级 + 尺寸匹配；
# 第二轮：仅按 A4 + 横/纵尺寸兜底，兼容不同 CAD 家族/本地化命名（空格/下划线/乘号/小数点写法差异）。
# land=$true 取 297×210 横向，否则取 210×297 纵向。
function Resolve-A4Media {
  param($Layout,[bool]$Land)
  $avail=@()
  try{ $avail=@($Layout.GetCanonicalMediaNames()) }catch{ return "" }
  if($avail.Count -eq 0){ return "" }
  $dims = if($Land){ @(297,210) } else { @(210,297) }
  $families = @("fullbleed","expand","isoa4")
  foreach($fam in $families){
    foreach($m in $avail){
      $k=ConvertTo-MediaKey $m
      if($k.Contains("a4") -and $k.Contains($fam) -and (Test-MediaSize $m $dims)){ return $m }
    }
  }
  foreach($m in $avail){
    $k=ConvertTo-MediaKey $m
    if($k.Contains("a4") -and (Test-MediaSize $m $dims)){ return $m }
  }
  return ""
}
