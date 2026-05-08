param(
  [string]$AvdName,
  [int]$BootTimeoutSeconds = 240,
  [switch]$ListAvds,
  [switch]$NoSnapshotLoad,
  [switch]$WipeData
)

$ErrorActionPreference = 'Stop'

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
    (Join-Path $userHome 'AppData\Local\Android\Sdk')
  ) | Where-Object { $_ } | Select-Object -Unique

  foreach ($sdkRoot in $sdkRoots) {
    Add-ToPathIfExists -PathEntry (Join-Path $sdkRoot 'platform-tools')
    Add-ToPathIfExists -PathEntry (Join-Path $sdkRoot 'emulator')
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

function Get-AvailableAvdNames {
  $avds = @(& emulator -list-avds 2>$null | Where-Object { $_ -and $_.Trim() })
  return @($avds)
}

function Get-ConnectedEmulatorIds {
  $lines = @(& adb devices 2>$null)
  if (-not $lines) {
    return @()
  }

  $deviceIds = @(
    $lines |
      Select-Object -Skip 1 |
      ForEach-Object { $_.Trim() } |
      Where-Object { $_ } |
      ForEach-Object {
        $parts = $_ -split '\s+'
        if ($parts.Length -ge 2 -and $parts[1] -eq 'device' -and $parts[0] -like 'emulator-*') {
          $parts[0]
        }
      } |
      Where-Object { $_ }
  )

  return @($deviceIds)
}

function Get-AvdNameForDevice {
  param(
    [Parameter(Mandatory = $true)]
    [string]$DeviceId
  )

  $name = (& adb -s $DeviceId emu avd name 2>$null | Out-String).Trim()
  if (-not $name -or $name -match 'KO:') {
    return $null
  }

  return $name
}

function Resolve-TargetAvdName {
  param(
    [string]$RequestedAvdName
  )

  $availableAvds = @(Get-AvailableAvdNames)
  if ($availableAvds.Count -eq 0) {
    throw 'No Android Virtual Devices were found. Create an AVD in Android Studio first.'
  }

  if ($RequestedAvdName) {
    if ($availableAvds -notcontains $RequestedAvdName) {
      throw "AVD '$RequestedAvdName' was not found. Available AVDs: $($availableAvds -join ', ')"
    }

    return $RequestedAvdName
  }

  if ($availableAvds.Count -eq 1) {
    return $availableAvds[0]
  }

  throw "Multiple AVDs were found. Re-run with -AvdName. Available AVDs: $($availableAvds -join ', ')"
}

function Find-RunningEmulatorForAvd {
  param(
    [Parameter(Mandatory = $true)]
    [string]$TargetAvdName
  )

  foreach ($deviceId in @(Get-ConnectedEmulatorIds)) {
    $runningAvdName = Get-AvdNameForDevice -DeviceId $deviceId
    if ($runningAvdName -eq $TargetAvdName) {
      return $deviceId
    }
  }

  return $null
}

function Start-TargetEmulator {
  param(
    [Parameter(Mandatory = $true)]
    [string]$TargetAvdName
  )

  $emulatorArgs = @(
    '-avd', $TargetAvdName,
    '-timezone', 'Asia/Manila'
  )

  if ($NoSnapshotLoad) {
    $emulatorArgs += '-no-snapshot-load'
  }

  if ($WipeData) {
    $emulatorArgs += '-wipe-data'
  }

  Write-Host "Starting Android emulator '$TargetAvdName'..."
  Start-Process -FilePath 'emulator' -ArgumentList $emulatorArgs | Out-Null
}

function Wait-ForEmulatorBoot {
  param(
    [Parameter(Mandatory = $true)]
    [string]$TargetAvdName,
    [Parameter(Mandatory = $true)]
    [int]$TimeoutSeconds
  )

  $deadline = (Get-Date).AddSeconds($TimeoutSeconds)

  do {
    $deviceId = Find-RunningEmulatorForAvd -TargetAvdName $TargetAvdName
    if ($deviceId) {
      $bootStatus = (& adb -s $deviceId shell getprop sys.boot_completed 2>$null | Out-String).Trim()
      if ($bootStatus -eq '1') {
        return $deviceId
      }
    }

    Start-Sleep -Seconds 2
  } while ((Get-Date) -lt $deadline)

  throw "Emulator '$TargetAvdName' did not finish booting within $TimeoutSeconds seconds."
}

function Set-EmulatorTimezoneToPhilippines {
  param(
    [Parameter(Mandatory = $true)]
    [string]$DeviceId
  )

  Write-Host "Configuring $DeviceId to use Asia/Manila..."
  & adb -s $DeviceId shell settings put global auto_time_zone 0 | Out-Null
  & adb -s $DeviceId shell settings put global auto_time 0 | Out-Null
  & adb -s $DeviceId shell setprop persist.sys.timezone Asia/Manila | Out-Null
  & adb -s $DeviceId shell am broadcast -a android.intent.action.TIMEZONE_CHANGED --es time-zone Asia/Manila | Out-Null

  $configuredTimezone = (& adb -s $DeviceId shell getprop persist.sys.timezone 2>$null | Out-String).Trim()
  if ($configuredTimezone -ne 'Asia/Manila') {
    throw "Timezone update did not stick. Expected 'Asia/Manila' but found '$configuredTimezone'."
  }

  $deviceDate = (& adb -s $DeviceId shell date 2>$null | Out-String).Trim()
  Write-Host "Timezone confirmed: $configuredTimezone"
  if ($deviceDate) {
    Write-Host "Device date: $deviceDate"
  }
}

Initialize-AndroidToolingEnvironment
Ensure-CommandExists -CommandName 'adb'
Ensure-CommandExists -CommandName 'emulator'

if ($ListAvds) {
  $avds = @(Get-AvailableAvdNames)
  if ($avds.Count -eq 0) {
    Write-Host 'No Android Virtual Devices were found.'
    exit 0
  }

  $avds | ForEach-Object { Write-Host $_ }
  exit 0
}

$targetAvdName = Resolve-TargetAvdName -RequestedAvdName $AvdName
$deviceId = Find-RunningEmulatorForAvd -TargetAvdName $targetAvdName

if (-not $deviceId) {
  Start-TargetEmulator -TargetAvdName $targetAvdName
}
else {
  Write-Host "Using already-running emulator '$targetAvdName' ($deviceId)."
}

$deviceId = Wait-ForEmulatorBoot -TargetAvdName $targetAvdName -TimeoutSeconds $BootTimeoutSeconds
Set-EmulatorTimezoneToPhilippines -DeviceId $deviceId

Write-Host ''
Write-Host "Emulator ready: $deviceId"
Write-Host "AVD: $targetAvdName"
Write-Host 'Timezone: Asia/Manila'
