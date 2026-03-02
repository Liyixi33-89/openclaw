# OpenClaw 服务终止脚本
# 用于终止 Gateway 和 TUI 两个服务

Write-Host "Stopping OpenClaw services..." -ForegroundColor Cyan
Write-Host ""

$found = $false

# 查找所有 openclaw 相关的 node 进程
$processes = Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue |
Where-Object { $_.CommandLine -like '*openclaw*' }

if ($processes) {
    foreach ($proc in $processes) {
        $type = if ($proc.CommandLine -like '*gateway*') { "Gateway" }
        elseif ($proc.CommandLine -like '*tui*') { "TUI" }
        else { "Unknown" }

        try {
            Stop-Process -Id $proc.ProcessId -Force -ErrorAction Stop
            Write-Host "  [OK] Stopped $type (PID: $($proc.ProcessId))" -ForegroundColor Green
            $found = $true
        }
        catch {
            Write-Host "  [FAIL] Failed to stop $type (PID: $($proc.ProcessId)): $_" -ForegroundColor Red
        }
    }
}

if (-not $found) {
    Write-Host "  No running OpenClaw processes found." -ForegroundColor Yellow
}

Write-Host ""
Write-Host "Done." -ForegroundColor Cyan
