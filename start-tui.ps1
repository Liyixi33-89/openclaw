# OpenClaw TUI 启动脚本
$env:OPENCLAW_GATEWAY_TOKEN = "local-dev-token-2025"

Write-Host "Connecting to OpenClaw Gateway..." -ForegroundColor Cyan
Write-Host ""

node openclaw.mjs tui --token local-dev-token-2025
