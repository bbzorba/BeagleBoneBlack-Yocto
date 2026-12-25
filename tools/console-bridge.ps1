# console bridge: everything received -> console.log; files dropped as send\*.txt are typed ("BREAK:x" = SysRq x); send\*.ym = YMODEM packets
param([string]$Dir,[int]$Min=600)
$log=[IO.File]::Open("$Dir\console.log",'Append','Write','ReadWrite'); $e=(Get-Date).AddMinutes($Min); $p=$null; $enc=[Text.Encoding]::GetEncoding(28591); $tail=''
function W($s){ $b=$enc.GetBytes($s); $log.Write($b,0,$b.Length); $log.Flush() }
function Ans($p,$want,$ms){ $t=[Diagnostics.Stopwatch]::StartNew(); while($t.ElapsedMilliseconds -lt $ms){ if($p.BytesToRead){ $c=$p.ReadByte(); if($want -contains $c){ return $c } } }; return -1 }
function Ym($p,$file){ $b=[IO.File]::ReadAllBytes($file); $n=$b.Length/1029; $t=[Diagnostics.Stopwatch]::StartNew()
  if((Ans $p @(67) 20000) -lt 0){ W("`n[ym: board does not ask for data]`n"); return }
  $p.DiscardInBuffer()
  for($i=0;$i -lt $n-1;$i++){ $ok=$false
    for($r=0;$r -lt 10 -and -not $ok;$r++){ $p.Write($b,$i*1029,1029); $a=Ans $p @(6,21,24) 3000; if($a -eq 6){$ok=$true} elseif($a -eq 24){ break } }
    if(-not $ok){ W("`n[ym: failed at packet $i, answer $a]`n"); $p.Write([byte[]](24,24,24),0,3); return }
    if($i -eq 0){ [void](Ans $p @(67) 3000) } }
  for($r=0;$r -lt 5;$r++){ $p.Write([byte[]](4),0,1); if((Ans $p @(6,21) 3000) -eq 6){ break } }
  [void](Ans $p @(67) 1500); $p.Write($b,($n-1)*1029,1029); [void](Ans $p @(6) 1500)
  W("`n[ym: $($n-2) packets sent in $([int]$t.Elapsed.TotalSeconds) s]`n") }
while((Get-Date) -lt $e -and -not (Test-Path "$Dir\stop")){
  try {
    if(-not $p -or -not $p.IsOpen){ $p=New-Object System.IO.Ports.SerialPort 'COM13',115200,None,8,One; $p.Encoding=$enc; $p.DtrEnable=$false; $p.RtsEnable=$false; $p.ReadBufferSize=65536; $p.Open(); W("`n[bridge open $(Get-Date -f HH:mm:ss)]`n") }
    $x=$p.ReadExisting()
    if($x){ W($x); $tail=($tail+$x); if($tail.Length -gt 400){$tail=$tail.Substring($tail.Length-400)}
      if((Test-Path "$Dir\catch") -and $tail -match 'Hit any key|Press SPACE|autoboot'){ $p.Write(' '); if($tail -match '=> ?$'){ $tail='' } } }
    foreach($f in (Get-ChildItem "$Dir\send" -Filter *.txt -ErrorAction SilentlyContinue | sort Name)){ $t=$enc.GetString([IO.File]::ReadAllBytes($f.FullName)); Remove-Item $f.FullName; if($t -match '^BREAK:(.)'){ $k=$Matches[1]; $p.BreakState=$true; Start-Sleep -Milliseconds 300; $p.BreakState=$false; Start-Sleep -Milliseconds 100; $p.Write($k) } else { $p.Write($t) } }
    foreach($f in (Get-ChildItem "$Dir\send" -Filter *.ym -ErrorAction SilentlyContinue)){ Ym $p $f.FullName; Remove-Item $f.FullName }
  } catch { W("`n[bridge: $($_.Exception.Message)]`n"); try{$p.Close()}catch{}; $p=$null; Start-Sleep -Milliseconds 700 }
  Start-Sleep -Milliseconds 20 }
if($p){$p.Close()}; $log.Close()
