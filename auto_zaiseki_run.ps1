# 在席ボード 自動更新の起動ラッパー(Claude アプリのスケジュール済みタスクから呼ぶ)
#   アプリのシェルにはコンソール窓がないため、node を起動すると新しい黒い窓(ターミナル)が開く。
#   その窓をサブ画面(主画面でない方)へ移してから node の終了を待ち、今回の実行分のログを標準出力に出す。
#   使い方: & auto_zaiseki_run.ps1 [-Dry] [-Test]
#     -Dry  … auto_zaiseki.mjs --dry(書き換えなし)
#     -Test … node は動かさず 10秒待つだけの窓を開く(窓の移動だけ確かめる)
param([switch]$Dry, [switch]$Test)
$ErrorActionPreference = 'Continue'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$log  = Join-Path $here 'auto_log.txt'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -Namespace ZB -Name Win -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
public struct RECT { public int Left, Top, Right, Bottom; }
'@

# サブ画面 = 主画面でない最初の画面。なければ主画面(移動しない)
$sub = [System.Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary } | Select-Object -First 1
$logLenBefore = if (Test-Path $log) { (Get-Item $log).Length } else { 0 }

# 起動前に見えているターミナル窓(Windows Terminal)を控える
function Get-TermWindows { @(Get-Process -Name WindowsTerminal -ErrorAction SilentlyContinue | ForEach-Object { $_.MainWindowHandle } | Where-Object { $_ -ne 0 }) }
$termBefore = Get-TermWindows

if ($Test) { $args2 = @('-e', 'setTimeout(()=>{},10000)') }
else       { $args2 = @('auto_zaiseki.mjs'); if ($Dry) { $args2 += '--dry' } }
$p = Start-Process -FilePath 'node' -ArgumentList $args2 -WorkingDirectory $here -PassThru

# 窓を探して(最大10秒)サブ画面へ移す
$moved = $null
if ($sub) {
  $x = $sub.Bounds.X + 40; $y = $sub.Bounds.Y + 40; $w = 1100; $h = 650
  for ($i = 0; $i -lt 20 -and -not $moved; $i++) {
    Start-Sleep -Milliseconds 500
    $cands = @()
    try { $p.Refresh(); if ($p.MainWindowHandle -ne 0) { $cands += $p.MainWindowHandle } } catch {}
    $cands += (Get-TermWindows | Where-Object { $termBefore -notcontains $_ })
    foreach ($hwnd in $cands) {
      [ZB.Win]::ShowWindow([IntPtr]$hwnd, 9) | Out-Null                              # SW_RESTORE
      if ([ZB.Win]::SetWindowPos([IntPtr]$hwnd, [IntPtr]::Zero, $x, $y, $w, $h, 0x0044)) {   # SWP_NOZORDER|SWP_SHOWWINDOW
        $r = New-Object ZB.Win+RECT; [ZB.Win]::GetWindowRect([IntPtr]$hwnd, [ref]$r) | Out-Null
        $moved = "窓をサブ画面へ移動: ($($r.Left),$($r.Top))-($($r.Right),$($r.Bottom))"
        break
      }
    }
  }
}
if (-not $moved) { $moved = if ($sub) { '窓が見つからず移動しませんでした(実行はそのまま続行)' } else { 'サブ画面なし(移動しない)' } }

$p.WaitForExit()
Write-Output $moved
Write-Output "node 終了コード: $($p.ExitCode)"
if (-not $Test -and (Test-Path $log)) {
  # 今回の実行で増えた分のログ
  $fs = [System.IO.File]::Open($log, 'Open', 'Read', 'ReadWrite')
  try { $fs.Seek($logLenBefore, 'Begin') | Out-Null; $sr = New-Object System.IO.StreamReader($fs, [System.Text.Encoding]::UTF8); $sr.ReadToEnd() } finally { $fs.Close() }
}
exit $p.ExitCode
