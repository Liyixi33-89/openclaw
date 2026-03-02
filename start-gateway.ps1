# OpenClaw Gateway 启动脚本
$env:OLLAMA_API_KEY = "ollama-local"
$env:OPENCLAW_GATEWAY_TOKEN = "local-dev-token-2025"
$env:OPENCLAW_SKIP_CHANNELS = "1"

Write-Host "Starting OpenClaw Gateway..." -ForegroundColor Cyan
Write-Host "Model: ollama/gpt-oss:120b-cloud" -ForegroundColor Green
Write-Host "WebSocket: ws://127.0.0.1:18789" -ForegroundColor Green
Write-Host ""

node openclaw.mjs gateway
