param(
  [string]$Device
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$backendPath = Join-Path $repoRoot 'backend'
$mobilePath = Join-Path $repoRoot 'mobile'

function Resolve-UserHome {
  if ($env:USERPROFILE -and (Test-Path -LiteralPath $env:USERPROFILE)) {
    return $env:USERPROFILE
  }

  if ($HOME -and (Test-Path -LiteralPath $HOME)) {
    return $HOME
  }

  throw 'Could not resolve a writable user home directory.'
}

function Add-ToPathIfExists {
  param(
    [Parameter(Mandatory = $true)]
    [string]$PathEntry
  )

  if (-not (Test-Path -LiteralPath $PathEntry)) {
    return
  }

  $pathEntries = ($env:Path -split ';') | Where-Object { $_ }
  if ($pathEntries -contains $PathEntry) {
    return
  }

  $env:Path = "$PathEntry;$env:Path"
}

function Initialize-AndroidToolingEnvironment {
  $userHome = Resolve-UserHome
  $env:HOME = $userHome

  if (-not $env:ANDROID_HOME -and $env:ANDROID_SDK_ROOT) {
    $env:ANDROID_HOME = $env:ANDROID_SDK_ROOT
  }

  if (-not $env:ANDROID_SDK_ROOT -and $env:ANDROID_HOME) {
    $env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
  }

  $androidUserHome = Join-Path $userHome '.android'
  $env:ANDROID_USER_HOME = $androidUserHome

  $avdHome = Join-Path $androidUserHome 'avd'
  if (Test-Path -LiteralPath $avdHome) {
    $env:ANDROID_AVD_HOME = $avdHome
  }

  $sdkRoots = @(
    $env:ANDROID_HOME
    $env:ANDROID_SDK_ROOT
    'C:\Android\sdk'
  ) | Where-Object { $_ } | Select-Object -Unique

  foreach ($sdkRoot in $sdkRoots) {
    Add-ToPathIfExists -PathEntry (Join-Path $sdkRoot 'platform-tools')
    Add-ToPathIfExists -PathEntry (Join-Path $sdkRoot 'emulator')
  }

  Add-ToPathIfExists -PathEntry 'C:\flutter\bin'
}

Initialize-AndroidToolingEnvironment

function Ensure-FileFromExample {
  param(
    [Parameter(Mandatory = $true)]
    [string]$TargetPath,
    [Parameter(Mandatory = $true)]
    [string]$ExamplePath
  )

  if (-not (Test-Path -LiteralPath $TargetPath)) {
    Copy-Item -LiteralPath $ExamplePath -Destination $TargetPath
    Write-Host "Created $TargetPath from example."
  }
}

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
Ensure-CommandExists -CommandName 'flutter'

Ensure-FileFromExample `
  -TargetPath (Join-Path $backendPath '.env') `
  -ExamplePath (Join-Path $backendPath '.env.example')

Ensure-FileFromExample `
  -TargetPath (Join-Path $mobilePath '.env') `
  -ExamplePath (Join-Path $mobilePath '.env.example')

if (-not (Test-Path -LiteralPath (Join-Path $backendPath 'node_modules'))) {
  Write-Host 'Installing backend dependencies...'
  Push-Location $backendPath
  try {
    npm install
  } finally {
    Pop-Location
  }
}

Write-Host 'Starting backend in a separate PowerShell window...'
$backendCommand = "Set-Location '$backendPath'; npm run start:dev"
Start-Process -FilePath 'powershell.exe' -ArgumentList @(
  '-NoExit',
  '-Command',
  $backendCommand
)

Push-Location $mobilePath
try {
  Write-Host 'Installing Flutter dependencies...'
  flutter pub get

  $flutterArgs = @('run')
  if ($Device) {
    $flutterArgs += @('-d', $Device)
  }

  Write-Host 'Starting Flutter app in the current terminal...'
  & flutter @flutterArgs
} finally {
  Pop-Location
}
