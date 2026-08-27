# create-release-keystore.ps1 - One-time release signing setup.
#
# Run this in your OWN terminal (Windows Terminal / PowerShell), not through a
# tool that captures stdout, because it prompts for a password.
#
#   cd E:\repo\renier-express\mobile
#   .\create-release-keystore.ps1
#
# It generates the release keystore, writes android/key.properties, and prints
# the SHA-1 / SHA-256 fingerprints you need for Firebase and the Google Maps
# key restriction.
#
# BACK UP THE KEYSTORE FILE AFTERWARDS. If it is lost, the app can never be updated
# under the same identity again - every tester would have to uninstall.

param(
    # .p12, not .jks: keytool warns that JKS is a proprietary legacy format
    # and PKCS12 is the industry standard. Gradle signs from either, so there
    # is no reason to start a brand new keystore on the deprecated one.
    [string]$KeystorePath = 'C:\keys\renier-express-release.p12',
    [string]$Alias        = 'renier-express',
    [string]$Dname        = 'CN=Renier Express, OU=Engineering, O=Renier Express, L=Manila, ST=NCR, C=PH'
)

$ErrorActionPreference = 'Stop'

# Resolve keytool: PATH first, then the JAVA_HOME / Program Files fallbacks.
$keytool = (Get-Command keytool -ErrorAction SilentlyContinue).Source
if (-not $keytool -and $env:JAVA_HOME) {
    $candidate = Join-Path $env:JAVA_HOME 'bin\keytool.exe'
    if (Test-Path $candidate) { $keytool = $candidate }
}
if (-not $keytool) {
    $candidate = Get-ChildItem 'C:\Program Files\*\*\bin\keytool.exe' -ErrorAction SilentlyContinue |
        Select-Object -First 1 -ExpandProperty FullName
    if ($candidate) { $keytool = $candidate }
}
if (-not $keytool) {
    throw 'keytool not found. Install a JDK 17, or add its bin directory to PATH.'
}
Write-Host "Using keytool: $keytool"

if (Test-Path -LiteralPath $KeystorePath) {
    throw "$KeystorePath already exists. Refusing to overwrite - that would orphan every APK already signed with it. Delete it deliberately if you are certain."
}

$keystoreDir = Split-Path -Parent $KeystorePath
if (-not (Test-Path -LiteralPath $keystoreDir)) {
    New-Item -ItemType Directory -Path $keystoreDir -Force | Out-Null
}

Write-Host ''
Write-Host 'Choose a strong keystore password. Nothing echoes as you type.' -ForegroundColor Cyan
Write-Host 'Save it in a password manager NOW - it cannot be recovered.' -ForegroundColor Yellow
$secure1 = Read-Host -Prompt 'Keystore password' -AsSecureString
$secure2 = Read-Host -Prompt 'Confirm password'  -AsSecureString

function ConvertFrom-SecureStringPlain {
    param([System.Security.SecureString]$Secure)
    $bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secure)
    try   { return [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

$password  = ConvertFrom-SecureStringPlain -Secure $secure1
$password2 = ConvertFrom-SecureStringPlain -Secure $secure2

if ($password -ne $password2) { throw 'Passwords do not match.' }
if ($password.Length -lt 8)   { throw 'keytool requires at least 6 characters; use at least 8.' }

Write-Host ''
Write-Host 'Generating keystore...'
& $keytool -genkeypair -v `
    -keystore $KeystorePath `
    -storetype PKCS12 `
    -keyalg RSA -keysize 2048 -validity 10000 `
    -alias $Alias `
    -dname $Dname `
    -storepass $password `
    -keypass $password

if ($LASTEXITCODE -ne 0) { throw "keytool failed with exit code $LASTEXITCODE." }

# key.properties lives next to this script, in android/.
$keyProps = Join-Path $PSScriptRoot 'android\key.properties'
# .Replace(), not -replace: the latter takes a REGEX, where a lone backslash
# is an invalid escape. Gradle's Properties.load() treats a backslash as an
# escape character too, so storeFile must use forward slashes.
$storeFileForGradle = $KeystorePath.Replace('\', '/')

@(
    "storeFile=$storeFileForGradle"
    "storePassword=$password"
    "keyAlias=$Alias"
    "keyPassword=$password"
) | Set-Content -Path $keyProps -Encoding ascii

Write-Host ''
Write-Host "Wrote $keyProps" -ForegroundColor Green
Write-Host ''
Write-Host '=== Fingerprints - add these to Firebase and the Maps key restriction ===' -ForegroundColor Cyan
& $keytool -list -v -keystore $KeystorePath -alias $Alias -storepass $password |
    Select-String -Pattern 'SHA1:|SHA256:'

Write-Host ''
Write-Host 'Next:' -ForegroundColor Cyan
Write-Host "  1. BACK UP $KeystorePath somewhere off this machine."
Write-Host '  2. Add the SHA-1 and SHA-256 above to the Firebase Android app.'
Write-Host '  3. Restrict the Google Maps key to package com.renierexpress.renier_express + SHA-1.'
Write-Host '  4. Run: flutter build apk --release'
