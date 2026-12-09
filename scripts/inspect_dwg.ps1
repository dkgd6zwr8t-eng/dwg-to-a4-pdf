param(
  [Parameter(Mandatory=$true)][string]$Dwg,
  [string]$OutJson=""
)
$ErrorActionPreference="Continue"

# 枚举模型空间中的图框：闭合多段线 + 大块参照。输出 JSON，供定位窗口。
# 过滤：w/h 阈值 100x80；整图超大外框(w 或 h > 1000)仍会列出，需在结果里人工剔除。

function New-Acad {
  $acad=$null
  for($c=1;$c -le 20 -and $null -eq $acad;$c++){
    try{$acad=[Runtime.InteropServices.Marshal]::GetActiveObject("AutoCAD.Application")}catch{}
    if($null -eq $acad){try{$acad=New-Object -ComObject AutoCAD.Application}catch{$acad=$null}}
    if($null -ne $acad){try{[void]$acad.Documents.Count}catch{$acad=$null;Start-Sleep 3}}
  }
  return $acad
}

$acad=New-Acad
if($null -eq $acad){"ERROR: cannot start AutoCAD";exit 1}
Start-Sleep 2
try{$acad.Visible=$false}catch{}

$doc=$null;$opened=$false
foreach($d in $acad.Documents){if($d.FullName -eq $Dwg){$doc=$d;break}}
if($null -eq $doc){
  for($i=0;$i -lt 10;$i++){try{$doc=$acad.Documents.Open($Dwg,$false);$opened=$true;break}catch{Start-Sleep 4}}
}
Start-Sleep 2
if($null -eq $doc){"ERROR: cannot open DWG";exit 1}

$ms=$doc.ModelSpace
$rows=New-Object System.Collections.ArrayList
for($i=0;$i -lt $ms.Count;$i++){
  $e=$ms.Item($i);$t=$e.ObjectName
  $a=$null;$b=$null
  try{[void]$e.GetBoundingBox([ref]$a,[ref]$b)}catch{continue}
  if($null -eq $a){continue}
  $w=[double]$b[0]-[double]$a[0];$h=[double]$b[1]-[double]$a[1]
  if($w -lt 100 -or $h -lt 80){continue}
  $closed=$false
  if($t -eq "AcDbPolyline"){try{$closed=[bool]$e.Closed}catch{}}
  if($t -eq "AcDbPolyline" -and -not $closed){continue}
  $row=[ordered]@{
    type = $t
    layer = $e.Layer
    name = if($t -eq "AcDbBlockReference"){$e.Name}else{""}
    ll = @([math]::Round($a[0],3),[math]::Round($a[1],3))
    ur = @([math]::Round($b[0],3),[math]::Round($b[1],3))
    w = [math]::Round($w,1); h = [math]::Round($h,1)
  }
  [void]$rows.Add($row)
}
$json=$rows | ConvertTo-Json -Depth 6
if($rows.Count -eq 1){$json="[$json]"}
if($OutJson -ne ""){$json | Out-File -FilePath $OutJson -Encoding UTF8}
$json
if($opened){$doc.Close($false)}
