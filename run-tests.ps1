# run-tests.ps1 — run all backend and mobile tests
# Usage: ./run-tests.ps1

$ErrorActionPreference = 'Stop'
$failed = $false

Write-Host "`n=== Backend: unit tests ===" -ForegroundColor Cyan
Push-Location backend
try {
    npm test -- --runInBand
} catch {
    $failed = $true
    Write-Host "Backend unit tests FAILED" -ForegroundColor Red
}
Pop-Location

Write-Host "`n=== Backend: E2E tests ===" -ForegroundColor Cyan
Push-Location backend
try {
    npm run test:e2e -- --runInBand
} catch {
    $failed = $true
    Write-Host "Backend E2E tests FAILED" -ForegroundColor Red
}
Pop-Location

Write-Host "`n=== Mobile: flutter test ===" -ForegroundColor Cyan
Push-Location mobile
try {
    flutter test
} catch {
    $failed = $true
    Write-Host "Flutter tests FAILED" -ForegroundColor Red
}
Pop-Location

Write-Host "`n=== Mobile: flutter analyze ===" -ForegroundColor Cyan
Push-Location mobile
try {
    flutter analyze
} catch {
    $failed = $true
    Write-Host "Flutter analyze FAILED" -ForegroundColor Red
}
Pop-Location

if ($failed) {
    Write-Host "`nOne or more test suites FAILED." -ForegroundColor Red
    exit 1
} else {
    Write-Host "`nAll test suites passed." -ForegroundColor Green
}
