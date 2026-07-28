param(
  [string]$TestRunId = [guid]::NewGuid().ToString(),
  [string]$ApiBaseUrl = "http://127.0.0.1:3000",
  [string]$BackendEnvFile = ".env.test",
  [string]$RiderEmail = "rider@renierexpress.local",
  [string]$RiderPassword = "rider123",
  [switch]$SkipMobileBuild,
  [switch]$SkipBackendBuild
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$backendDir = Join-Path $repoRoot "backend"
$mobileDir = Join-Path $repoRoot "mobile"
$memberEmail = "e2e+$($TestRunId.Substring(0,8))@renierexpress.local"
$memberName = "E2E Member $($TestRunId.Substring(0,8))"
$memberContact = "0917$((Get-Random -Minimum 1000000 -Maximum 9999999))"
$memberPassword = "Member123!"
$today = Get-Date -Format "yyyy-MM-dd"
$memberProfile = $null
$backendProc = $null
$backendReady = $false
$mobileAppId = "com.renierexpress.renier_express"
$runToken = $TestRunId.Substring(0, 8)
$backendStdOutLog = Join-Path $repoRoot ".e2e-backend.$runToken.out.log"
$backendStdErrLog = Join-Path $repoRoot ".e2e-backend.$runToken.err.log"
$backendNodeModules = Join-Path $backendDir "node_modules"

function Resolve-UserHome {
  if ($env:USERPROFILE -and (Test-Path -LiteralPath $env:USERPROFILE)) {
    return $env:USERPROFILE
  }

  if ($HOME -and (Test-Path -LiteralPath $HOME)) {
    return $HOME
  }

  throw "Could not resolve a writable user home directory."
}

function Add-ToPathIfExists {
  param([string]$PathEntry)

  if (-not $PathEntry -or -not (Test-Path -LiteralPath $PathEntry)) {
    return
  }

  $pathEntries = ($env:Path -split ';') | Where-Object { $_ }
  if ($pathEntries -contains $PathEntry) {
    return
  }

  $env:Path = "$PathEntry;$env:Path"
}

function Initialize-AndroidToolingEnvironment {
  $resolvedUserHome = Resolve-UserHome
  $env:HOME = $resolvedUserHome

  if (-not $env:ANDROID_HOME -and $env:ANDROID_SDK_ROOT) {
    $env:ANDROID_HOME = $env:ANDROID_SDK_ROOT
  }

  if (-not $env:ANDROID_SDK_ROOT -and $env:ANDROID_HOME) {
    $env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
  }

  $androidUserHome = Join-Path $resolvedUserHome '.android'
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
    Add-ToPathIfExists (Join-Path $sdkRoot 'platform-tools')
    Add-ToPathIfExists (Join-Path $sdkRoot 'emulator')
  }

  Add-ToPathIfExists 'C:\flutter\bin'
  return $resolvedUserHome
}

$resolvedUserHome = Initialize-AndroidToolingEnvironment

function Resolve-MaestroCommand {
  $command = Get-Command maestro -ErrorAction SilentlyContinue
  if ($command) {
    return $command.Source
  }

  $candidatePaths = @(
    $env:MAESTRO_CLI,
    "C:\Program Files\maestro\bin\maestro.bat",
    "C:\Program Files\maestro\bin\maestro.exe",
    "C:\Program Files\maestro\bin\maestro",
    (Join-Path $resolvedUserHome ".maestro\bin\maestro.exe"),
    (Join-Path $resolvedUserHome ".maestro\bin\maestro.bat"),
    (Join-Path $resolvedUserHome ".maestro\bin\maestro.cmd"),
    (Join-Path $resolvedUserHome ".maestro\bin\maestro")
  ) | Where-Object { $_ }

  foreach ($candidate in $candidatePaths) {
    if (Test-Path $candidate) {
      return (Resolve-Path $candidate).Path
    }
  }

  throw @"
Maestro CLI was not found.

Install it first, or set MAESTRO_CLI to the full executable path.
Common install location on Windows: $resolvedUserHome\.maestro\bin\maestro.exe
"@
}

function Resolve-BackendEnvFilePath {
  param([string]$RequestedPath)

  $candidatePaths = @()

  if ([System.IO.Path]::IsPathRooted($RequestedPath)) {
    $candidatePaths += $RequestedPath
  }
  else {
    $candidatePaths += (Join-Path $backendDir $RequestedPath)
  }

  if ($RequestedPath -eq ".env.test") {
    $candidatePaths += (Join-Path $backendDir ".env")
  }

  foreach ($candidate in $candidatePaths) {
    if (Test-Path $candidate) {
      return (Resolve-Path $candidate).Path
    }
  }

  throw "No backend env file found. Tried: $($candidatePaths -join ', ')"
}

$resolvedBackendEnvFile = Resolve-BackendEnvFilePath $BackendEnvFile
$maestroCommand = Resolve-MaestroCommand
$apiUri = [System.Uri]$ApiBaseUrl

function Test-TcpPortAvailable {
  param([int]$Port)

  try {
    $listeners = [System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()
    return -not ($listeners | Where-Object { $_.Port -eq $Port } | Select-Object -First 1)
  }
  catch {
    return $false
  }
}

function Resolve-AvailableApiBaseUrl {
  param([string]$RequestedApiBaseUrl)

  $uri = [System.Uri]$RequestedApiBaseUrl
  $startPort = $uri.Port

  for ($candidatePort = $startPort; $candidatePort -lt ($startPort + 20); $candidatePort++) {
    if (Test-TcpPortAvailable $candidatePort) {
      $builder = [System.UriBuilder]::new($uri)
      $builder.Port = $candidatePort
      $builder.Path = ""
      $builder.Query = ""
      $builder.Fragment = ""
      return $builder.Uri.AbsoluteUri.TrimEnd('/')
    }
  }

  throw "Could not find a free port starting from $startPort"
}

$ApiBaseUrl = Resolve-AvailableApiBaseUrl $ApiBaseUrl
$apiUri = [System.Uri]$ApiBaseUrl
$apiPort = $apiUri.Port

function Invoke-NodeHelper {
  param(
    [string]$HelperPath,
    [string[]]$Arguments
  )

  Push-Location $backendDir
  try {
    $env:API_BASE_URL = $ApiBaseUrl
    $env:TEST_RUN_ID = $TestRunId
    $env:NODE_PATH = $backendNodeModules
    & node "--env-file=$resolvedBackendEnvFile" "-r" "ts-node/register/transpile-only" $HelperPath @Arguments
    if ($LASTEXITCODE -ne 0) {
      throw "Helper failed: $HelperPath $($Arguments -join ' ')"
    }
  }
  finally {
    Pop-Location
  }
}

function Invoke-NodeHelperJson {
  param(
    [string]$HelperPath,
    [string[]]$Arguments
  )

  $output = Invoke-NodeHelper $HelperPath $Arguments
  $jsonText = ($output | Out-String).Trim()
  if (-not $jsonText) {
    throw "Helper returned no JSON output: $HelperPath $($Arguments -join ' ')"
  }
  return $jsonText | ConvertFrom-Json
}

function Invoke-ApiReset {
  param([string]$RunId)
  $headers = @{}
  if ($script:TestResetSecret) {
    $headers['x-test-reset-secret'] = $script:TestResetSecret
  }
  Invoke-RestMethod -Method Post -Uri "$ApiBaseUrl/admin/test/reset?test_run_id=$RunId" -Headers $headers | Out-Null
}

function Get-ConnectedAndroidDeviceIds {
  [string[]]$deviceIds = @()
  $lines = & adb devices 2>$null
  if ($LASTEXITCODE -ne 0 -or -not $lines) {
    return ,$deviceIds
  }

  $deviceIds = @(
    $lines |
      Select-Object -Skip 1 |
      ForEach-Object { $_.Trim() } |
      Where-Object { $_ -and ($_ -notmatch '^List of devices attached') } |
      ForEach-Object {
        $parts = $_ -split '\s+'
        if ($parts.Length -ge 2 -and $parts[1] -eq 'device') {
          $parts[0]
        }
      } |
      Where-Object { $_ }
  )

  return ,$deviceIds
}

function Wait-ForAndroidDeviceReady {
  param(
    [int]$BootTimeoutSeconds = 180
  )

  [string[]]$deviceIds = @(Get-ConnectedAndroidDeviceIds)
  if ($deviceIds.Count -eq 0) {
    $availableAvds = @(& emulator -list-avds 2>$null | Where-Object { $_ })

    if ($availableAvds.Count -eq 1) {
      Write-Host "No Android device detected. Starting emulator '$($availableAvds[0])'..."
      Start-Process -FilePath "emulator" -ArgumentList @("-avd", $availableAvds[0])
    }
    elseif ($availableAvds.Count -gt 1) {
      throw "No Android device/emulator detected. Start an emulator before running E2E. Available AVDs: $($availableAvds -join ', ')"
    }
    else {
      throw "No Android device/emulator detected and no AVDs were found. Start an emulator or connect a device, then re-run the script."
    }
  }

  & adb wait-for-device | Out-Null
  if ($LASTEXITCODE -ne 0) {
    throw "adb could not connect to a device/emulator."
  }

  $deadline = (Get-Date).AddSeconds($BootTimeoutSeconds)
  do {
    $deviceIds = @(Get-ConnectedAndroidDeviceIds)
    if ($deviceIds.Count -gt 0) {
      $deviceId = $deviceIds | Select-Object -First 1
      $bootStatus = (& adb -s $deviceId shell getprop sys.boot_completed 2>$null | Out-String).Trim()
      if ($bootStatus -eq '1') {
        Write-Host "Android device ready: $deviceId"
        return $deviceId
      }
    }

    Start-Sleep -Seconds 2
  } while ((Get-Date) -lt $deadline)

  throw "Android device/emulator was detected but did not finish booting within $BootTimeoutSeconds seconds."
}

function Stop-MobileAppUnderTest {
  try {
    & adb shell am force-stop $mobileAppId | Out-Null
  }
  catch {
    Write-Warning "Unable to force-stop $mobileAppId before cleanup: $_"
  }
}

function Wait-ForHealth {
  param([string]$HealthUrl)
  for ($attempt = 0; $attempt -lt 60; $attempt++) {
    if ($backendProc -and $backendProc.HasExited) {
      $stderr = if (Test-Path $backendStdErrLog) {
        (Get-Content $backendStdErrLog -Tail 20) -join [Environment]::NewLine
      }
      else {
        ""
      }
      throw "Backend process exited before health check passed. ExitCode=$($backendProc.ExitCode)`n$stderr"
    }

    try {
      $health = Invoke-RestMethod -Method Get -Uri $HealthUrl
      $healthStatus = $null
      if ($health -and $health.PSObject.Properties.Name -contains "status") {
        $healthStatus = $health.status
      }
      elseif (
        $health -and
        $health.PSObject.Properties.Name -contains "data" -and
        $health.data -and
        $health.data.PSObject.Properties.Name -contains "status"
      ) {
        $healthStatus = $health.data.status
      }

      if ($healthStatus -eq "ok") {
        return
      }
    }
    catch {
      Start-Sleep -Seconds 2
      continue
    }
    Start-Sleep -Seconds 2
  }

  throw "Backend health check did not pass at $HealthUrl"
}

$androidDeviceId = Wait-ForAndroidDeviceReady

try {
  Write-Host "E2E test run id: $TestRunId"
  Write-Host "Member email: $memberEmail"
  Write-Host "Backend env file: $resolvedBackendEnvFile"
  Write-Host "API base URL: $ApiBaseUrl"
  Write-Host "Maestro CLI: $maestroCommand"
  Write-Host "Backend stdout log: $backendStdOutLog"
  Write-Host "Backend stderr log: $backendStdErrLog"

  Push-Location $backendDir
  try {
    if (-not $SkipBackendBuild) {
      npm run build
      if ($LASTEXITCODE -ne 0) {
        throw "backend build failed"
      }
    }

    $previousEnableTestReset = $env:ENABLE_TEST_RESET
    $previousUseInMemoryStore = $env:USE_IN_MEMORY_STORE
    $previousPort = $env:PORT
    $previousNodePath = $env:NODE_PATH
    $previousTestResetSecret = $env:TEST_RESET_SECRET
    $previousDisableRateLimit = $env:DISABLE_RATE_LIMIT

    # Secret the reset endpoint requires (constant-time compared server-side).
    # Kept in a script-scoped variable so it survives the env restore below and
    # can be sent as the x-test-reset-secret header by Invoke-ApiReset.
    $script:TestResetSecret = [guid]::NewGuid().ToString('N')

    $env:ENABLE_TEST_RESET = 'true'
    $env:TEST_RESET_SECRET = $script:TestResetSecret
    # Deterministic test runs must not be rate limited.
    $env:DISABLE_RATE_LIMIT = 'true'
    $env:USE_IN_MEMORY_STORE = 'false'
    $env:PORT = "$apiPort"
    $env:NODE_PATH = $backendNodeModules

    $backendProc = Start-Process `
      -FilePath "node" `
      -ArgumentList @("--env-file=$resolvedBackendEnvFile", "dist/src/main.js") `
      -WorkingDirectory $backendDir `
      -WindowStyle Hidden `
      -RedirectStandardOutput $backendStdOutLog `
      -RedirectStandardError $backendStdErrLog `
      -PassThru

    $env:ENABLE_TEST_RESET = $previousEnableTestReset
    $env:USE_IN_MEMORY_STORE = $previousUseInMemoryStore
    $env:PORT = $previousPort
    $env:NODE_PATH = $previousNodePath
    $env:TEST_RESET_SECRET = $previousTestResetSecret
    $env:DISABLE_RATE_LIMIT = $previousDisableRateLimit
  }
  finally {
    Pop-Location
  }

  Wait-ForHealth "$ApiBaseUrl/health"
  Invoke-ApiReset $TestRunId
  $backendReady = $true

  if (-not $SkipMobileBuild) {
    Push-Location $mobileDir
    try {
      flutter build apk --debug `
        --dart-define=API_BASE_URL=$ApiBaseUrl `
        --dart-define=ENV=test `
        --dart-define=TEST_RUN_ID=$TestRunId
      if ($LASTEXITCODE -ne 0) {
        throw "mobile build failed"
      }

      $apkPath = (Resolve-Path "build\app\outputs\flutter-apk\app-debug.apk").Path
      $adbInstallOutput = & adb -s $androidDeviceId install -r $apkPath 2>&1
      if ($LASTEXITCODE -ne 0) {
        $adbErrorText = ($adbInstallOutput | Out-String).Trim()
        throw "adb install failed for device $androidDeviceId`n$adbErrorText"
      }
    }
    finally {
      Pop-Location
    }
  }

  $maestroEnv = @(
    "--env", "TEST_RUN_ID=$TestRunId",
    "--env", "E2E_MEMBER_NAME=$memberName",
    "--env", "E2E_MEMBER_EMAIL=$memberEmail",
    "--env", "E2E_MEMBER_CONTACT=$memberContact",
    "--env", "E2E_MEMBER_PASSWORD=$memberPassword",
    "--env", "E2E_RIDER_EMAIL=$RiderEmail",
    "--env", "E2E_RIDER_PASSWORD=$RiderPassword"
  )

  & $maestroCommand test @maestroEnv (Join-Path $repoRoot "flows\auth-member-register.yaml")
  if ($LASTEXITCODE -ne 0) { throw "auth-member-register flow failed" }

  $memberProfile = Invoke-NodeHelperJson "..\e2e\helpers\db-assert.ts" @(
    "expect-profile-state",
    "--test-run-id", $TestRunId,
    "--email", $memberEmail,
    "--registration-status", "pending",
    "--is-active", "true"
  )

  $approvalMaestroEnv = $maestroEnv + @(
    "--env", "E2E_MEMBER_ID=$($memberProfile.id)"
  )

  & $maestroCommand test @approvalMaestroEnv (Join-Path $repoRoot "flows\admin-approve-member.yaml")
  if ($LASTEXITCODE -ne 0) { throw "admin-approve-member flow failed" }

  Invoke-NodeHelper "..\e2e\helpers\db-assert.ts" @(
    "expect-profile-state",
    "--test-run-id", $TestRunId,
    "--email", $memberEmail,
    "--registration-status", "approved",
    "--is-active", "true"
  )

  & $maestroCommand test @maestroEnv (Join-Path $repoRoot "flows\member-book-happy-path.yaml")
  if ($LASTEXITCODE -ne 0) { throw "member-book-happy-path flow failed" }

  Invoke-NodeHelper "..\e2e\helpers\db-assert.ts" @("expect-order-status", "--test-run-id", $TestRunId, "--status", "confirmed")

  & $maestroCommand test @maestroEnv (Join-Path $repoRoot "flows\admin-generate-batches.yaml")
  if ($LASTEXITCODE -ne 0) { throw "admin-generate-batches flow failed" }

  $deliveryContext = Invoke-NodeHelperJson "..\e2e\helpers\db-assert.ts" @(
    "latest-delivery-context",
    "--test-run-id", $TestRunId
  )
  if (-not $deliveryContext.batchId) {
    throw "No batch was created for test run $TestRunId after admin-generate-batches."
  }
  Write-Host "Generated batch id: $($deliveryContext.batchId)"

  $riderContext = Invoke-NodeHelperJson "..\e2e\helpers\db-assert.ts" @(
    "find-rider",
    "--email", $RiderEmail
  )
  Write-Host "Resolved rider id: $($riderContext.riderId)"

  $batchMaestroEnv = $maestroEnv + @(
    "--env", "E2E_BATCH_ID=$($deliveryContext.batchId)",
    "--env", "E2E_RIDER_ID=$($riderContext.riderId)"
  )

  & $maestroCommand test @batchMaestroEnv (Join-Path $repoRoot "flows\admin-assign-batch-rider.yaml")
  if ($LASTEXITCODE -ne 0) { throw "admin-assign-batch-rider flow failed" }

  Invoke-NodeHelper "..\e2e\helpers\db-assert.ts" @(
    "expect-batch-assignment",
    "--batch-id", $deliveryContext.batchId,
    "--rider-id", $riderContext.riderId,
    "--is-confirmed", "true"
  )

  Invoke-NodeHelper "..\e2e\helpers\db-assert.ts" @("expect-order-status", "--test-run-id", $TestRunId, "--status", "assigned")

  & $maestroCommand test @maestroEnv (Join-Path $repoRoot "flows\rider-progress-to-pod-ready.yaml")
  if ($LASTEXITCODE -ne 0) { throw "rider-progress-to-pod-ready flow failed" }

  Invoke-NodeHelper "..\e2e\helpers\db-assert.ts" @("expect-order-status", "--test-run-id", $TestRunId, "--status", "out_for_delivery")

  & $maestroCommand test @maestroEnv (Join-Path $repoRoot "flows\rider-pod-capture-happy.yaml")
  if ($LASTEXITCODE -ne 0) { throw "rider-pod-capture-happy flow failed" }

  Invoke-NodeHelper "..\e2e\helpers\db-assert.ts" @("expect-order-status", "--test-run-id", $TestRunId, "--status", "delivered")

  & $maestroCommand test @maestroEnv (Join-Path $repoRoot "flows\member-sees-delivered.yaml")
  if ($LASTEXITCODE -ne 0) { throw "member-sees-delivered flow failed" }

  & $maestroCommand test @maestroEnv (Join-Path $repoRoot "flows\member-receives-delivery-notification.yaml")
  if ($LASTEXITCODE -ne 0) { throw "member-receives-delivery-notification flow failed" }

  Invoke-NodeHelper "..\e2e\helpers\db-assert.ts" @("summary", "--test-run-id", $TestRunId)
}
finally {
  if ($backendReady) {
    Stop-MobileAppUnderTest

    try {
      Invoke-ApiReset $TestRunId
    }
    catch {
      Write-Warning "Cleanup reset failed: $_"
    }

    try {
      Invoke-NodeHelper "..\e2e\helpers\db-assert.ts" @("verify-cleanup", "--test-run-id", $TestRunId)
    }
    catch {
      Write-Warning "Cleanup verification failed: $_"
    }
  }
  else {
    Write-Warning "Skipping cleanup reset and verification because the E2E backend never became ready."
  }

  if ($backendProc -and -not $backendProc.HasExited) {
    Stop-Process -Id $backendProc.Id -Force
  }
}
