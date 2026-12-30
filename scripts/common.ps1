# 源图保护：只读打开、安全关闭与锁残留清理；A4 纸张名按当前 CAD 实际能力解析。
# 目标：任何异常路径下都不回写、不占用源 DWG。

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

# 按当前 CAD 实际提供的纸张名解析 A4 纸张（不同 CAD 家族命名不同，硬编码会静默回退）。
# 优先级：full_bleed（满幅）→ expand（扩展）→ ISO_A4（标准可打印区）。
# land=$true 取 297×210 横向，否则取 210×297 纵向。
function Resolve-A4Media {
  param($Layout,[bool]$Land)
  $avail=@()
  try{ $avail=@($Layout.GetCanonicalMediaNames()) }catch{ return "" }
  $size = if($Land){ "(297.00_x_210.00_MM)" } else { "(210.00_x_297.00_MM)" }
  foreach($fam in @("ISO_full_bleed_A4_","ISO_expand_A4_","ISO_A4_")){
    $cand=$fam + $size
    if($avail -contains $cand){ return $cand }
  }
  return ""
}
