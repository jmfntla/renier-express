# update-dev-ip.ps1
# Detects this machine's current LAN IP and writes it into mobile/.env so the
# Flutter app can reach the backend from a physical device on the same network.
# Run this script whenever you switch networks, then hot-restart the Flutter app.

$envFile = Join-Path $PSScriptRoot "mobile\.env"

if (-not (Test-Path $envFile)) {
    Write-Error "Could not find $envFile"
    exit 1
}

# Prefer a DHCP-assigned IPv4 address (i.e. a real LAN address)
$ip = Get-NetIPAddress -AddressFamily IPv4 |
    Where-Object { $_.PrefixOrigin -eq 'Dhcp' } |
    Select-Object -First 1 -ExpandProperty IPAddress

# Fallback: any non-loopback, non-link-local IPv4
if (-not $ip) {
    $ip = Get-NetIPAddress -AddressFamily IPv4 |
        Where-Object {
            $_.IPAddress -notmatch '^127\.' -and
            $_.IPAddress -notmatch '^169\.254\.'
        } |
        Select-Object -First 1 -ExpandProperty IPAddress
}

if (-not $ip) {
    Write-Error "No LAN IP detected. Make sure you are connected to a network."
    exit 1
}

$apiUrl = "http://${ip}:3000"

Write-Host ""
Write-Host "Detected LAN IP : $ip"
Write-Host "Backend URL     : $apiUrl"
Write-Host ""

$content = [System.IO.File]::ReadAllText($envFile)
$content = $content -replace '(?m)^API_BASE_URL=.*$',     "API_BASE_URL=$apiUrl"
$content = $content -replace '(?m)^API_LAN_BASE_URL=.*$', "API_LAN_BASE_URL=$apiUrl"

# Write back as UTF-8 without BOM so flutter_dotenv parses it cleanly
[System.IO.File]::WriteAllText($envFile, $content, [System.Text.UTF8Encoding]::new($false))

Write-Host "mobile\.env updated."
Write-Host "Now hot-restart the Flutter app (press R in your 'flutter run' session)."
Write-Host ""
