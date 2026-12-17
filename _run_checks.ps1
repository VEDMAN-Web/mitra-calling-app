$ErrorActionPreference = "Continue"
$proj = "e:\Mohit Kikani - SBT Client Project Work\project\mitra-calling-app"
Set-Location $proj

Write-Host "=== BUILD ===" -ForegroundColor Cyan
$buildOut = & npm run build 2>&1
if ($LASTEXITCODE -eq 0) {
    Write-Host "BUILD: PASSED (zero TypeScript errors)" -ForegroundColor Green
} else {
    Write-Host "BUILD: FAILED" -ForegroundColor Red
    $buildOut | Write-Host
}
Write-Host "Build exit code: $LASTEXITCODE"

Write-Host ""
Write-Host "=== TEST:E2E ===" -ForegroundColor Cyan
$e2eOut = & npm run test:e2e 2>&1
$e2eOut | Write-Host
if ($LASTEXITCODE -eq 0) {
    Write-Host "E2E: PASSED" -ForegroundColor Green
} else {
    Write-Host "E2E: FAILED" -ForegroundColor Red
}
Write-Host "E2E exit code: $LASTEXITCODE"

Write-Host ""
Write-Host "=== TEST:UNIT ===" -ForegroundColor Cyan
$unitOut = & npm run test:unit 2>&1
$unitOut | Write-Host
if ($LASTEXITCODE -eq 0) {
    Write-Host "UNIT: PASSED" -ForegroundColor Green
} else {
    Write-Host "UNIT: FAILED" -ForegroundColor Red
}
Write-Host "Unit exit code: $LASTEXITCODE"
