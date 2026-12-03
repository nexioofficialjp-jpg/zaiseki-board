# 在席ボード 自動更新の起動ラッパー(Claude アプリのスケジュール済みタスクから呼ぶ)
#   アプリのシェルにはコンソール窓がないため、そのまま node を起動すると黒いターミナル窓が新しく開く。
#   ここでは node を「窓なし(Hidden)」で起動して終了を待ち、今回の実行分のログ(auto_log.txt の増分)を標準出力に出す。
#   使い方: & auto_zaiseki_run.ps1 [-Dry] [-Test]
#     -Dry  … auto_zaiseki.mjs --dry(書き換えなし)
#     -Test … node は動かさず 10秒待つだけ(窓が出ないことの確認用)
param([switch]$Dry, [switch]$Test)
$ErrorActionPreference = 'Continue'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$log  = Join-Path $here 'auto_log.txt'
$logLenBefore = if (Test-Path $log) { (Get-Item $log).Length } else { 0 }

if ($Test) { $args2 = @('-e', 'setTimeout(()=>{},10000)') }
else       { $args2 = @('auto_zaiseki.mjs'); if ($Dry) { $args2 += '--dry' } }

# 窓なしで起動。node の子(ログインスイッチの cli.mjs)も同じ見えないコンソールを受け継ぐ
$p = Start-Process -FilePath 'node' -ArgumentList $args2 -WorkingDirectory $here -WindowStyle Hidden -PassThru
$p.WaitForExit()
Write-Output "node 終了コード: $($p.ExitCode)"
if (-not $Test -and (Test-Path $log)) {
  # 今回の実行で増えた分のログ
  $fs = [System.IO.File]::Open($log, 'Open', 'Read', 'ReadWrite')
  try { $fs.Seek($logLenBefore, 'Begin') | Out-Null; $sr = New-Object System.IO.StreamReader($fs, [System.Text.Encoding]::UTF8); $sr.ReadToEnd() } finally { $fs.Close() }
}
exit $p.ExitCode
