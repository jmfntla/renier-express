# start-local.ps1 — Start the NestJS API locally.
#
# This is a tool for writing backend code, not a way to run the product. The
# app that testers and the mobile client use is the deployed Railway service:
#   https://renier-api-staging.up.railway.app
#
# The Flutter app does NOT talk to this server. It resolves a single host from
# mobile/.env (API_BASE_URL) and always hits the deployed API, so there is no
# longer any reason to boot both together — run the app with `cd mobile;
# flutter run`.
#
# backend/.env defaults to PERSISTENCE_MODE=postgres, matching staging and
# production. Set DATABASE_URL and JWT_SECRET before first run.

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$backendPath = Join-Path $repoRoot 'backend'

function Ensure-CommandExists {
  param(
    [Parameter(Mandatory = $true)]
    [string]$CommandName
  )

  if (-not (Get-Command $CommandName -ErrorAction SilentlyContinue)) {
    throw "Required command '$CommandName' was not found in PATH."
  }
}

Ensure-CommandExists -CommandName 'npm'

$backendEnv = Join-Path $backendPath '.env'
if (-not (Test-Path -LiteralPath $backendEnv)) {
  Copy-Item -LiteralPath (Join-Path $backendPath '.env.example') -Destination $backendEnv
  Write-Host "Created $backendEnv from the example."
  Write-Host "Set DATABASE_URL and JWT_SECRET in it before continuing." -ForegroundColor Yellow
}

if (-not (Test-Path -LiteralPath (Join-Path $backendPath 'node_modules'))) {
  Write-Host 'Installing backend dependencies...'
  Push-Location $backendPath
  try {
    npm install
  } finally {
    Pop-Location
  }
}

Push-Location $backendPath
try {
  Write-Host 'Starting NestJS API...'
  npm run start:dev
} finally {
  Pop-Location
}
