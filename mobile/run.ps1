# run.ps1 — Start the Flutter app wired to the local backend.
# Usage: .\run.ps1 [extra flutter run args, e.g. -d <deviceId>]

# Resolve adb even when platform-tools is not on PATH yet.
$adbCandidates = @(
    (Join-Path $env:ANDROID_SDK_ROOT 'platform-tools\adb.exe'),
    (Join-Path $env:ANDROID_HOME 'platform-tools\adb.exe'),
    'C:\Android\sdk\platform-tools\adb.exe'
) | Where-Object { $_ -and (Test-Path $_) }

$adbCommand = $adbCandidates | Select-Object -First 1
if (-not $adbCommand) {
    $adbCommand = 'adb'
}

# For physical devices over USB: tunnel phone's localhost:3000 to this machine.
& $adbCommand reverse tcp:3000 tcp:3000
if ($LASTEXITCODE -eq 0) {
    Write-Host "ADB reverse active: phone localhost:3000 -> host port 3000"
} else {
    Write-Host "No ADB device (or adb not found) - continuing without USB tunnel."
}

# For emulators / WiFi: detect this machine's LAN IP as a fallback URL.
$ip = Get-NetIPAddress -AddressFamily IPv4 |
    Where-Object { $_.PrefixOrigin -eq 'Dhcp' } |
    Select-Object -First 1 -ExpandProperty IPAddress

if (-not $ip) {
    $ip = Get-NetIPAddress -AddressFamily IPv4 |
        Where-Object { $_.IPAddress -notmatch '^127\.' -and $_.IPAddress -notmatch '^169\.254\.' } |
        Select-Object -First 1 -ExpandProperty IPAddress
}

$lanUrl = if ($ip) { "http://${ip}:3000" } else { "http://localhost:3000" }
Write-Host "LAN fallback URL: $lanUrl"

flutter run `
    --dart-define="API_BASE_URL=http://localhost:3000" `
    --dart-define="API_LAN_BASE_URL=$lanUrl" `
    @args
