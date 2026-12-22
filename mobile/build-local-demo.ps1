param([Parameter(Mandatory=$true)][ipaddress]$ServerIP, [string]$KakaoKey = $env:RALLY_KAKAO_NATIVE_KEY)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
if ($KakaoKey -notmatch '^[0-9a-fA-F]{32}$') { throw 'Provide the Kakao native app key using -KakaoKey.' }
$api = "http://$($ServerIP.IPAddressToString):8080/rally-mvc/api"
$previous = $env:RALLY_LOCAL_DEMO_SIGNING
try {
    $env:RALLY_LOCAL_DEMO_SIGNING = 'true'
    flutter build apk --release "--dart-define=RALLY_API_BASE_URL=$api" "--dart-define=RALLY_KAKAO_NATIVE_KEY=$KakaoKey"
    if ($LASTEXITCODE -ne 0) { throw 'Flutter build failed.' }
} finally {
    $env:RALLY_LOCAL_DEMO_SIGNING = $previous
}
$apk = (Resolve-Path 'build\app\outputs\flutter-apk\app-release.apk').Path
$sdk = (Get-Content android\local.properties | Where-Object { $_ -match '^sdk.dir=' } | Select-Object -First 1) -replace '^sdk.dir=', ''
$sdk = $sdk.Replace('\\','\').Replace('\:',':')
$signer = Get-ChildItem "$sdk\build-tools\*\apksigner.bat" | Sort-Object FullName -Descending | Select-Object -First 1
if (!$signer) { throw 'Install Android SDK Build Tools to check signing.' }
$cert = & $signer.FullName verify --print-certs $apk
if ($LASTEXITCODE -ne 0) { throw 'APK signature verification failed.' }
$cert | Where-Object { $_ -match 'certificate SHA-(1|256) digest' }
Write-Host "Verified demo APK: $apk"
try {
    $keys = Invoke-RestMethod "$api/members/oauth/keys" -TimeoutSec 8
    foreach ($name in @('naver','googleAndroid')) {
        if ([string]::IsNullOrWhiteSpace($keys.$name)) { Write-Warning "Missing server setting: $name" }
        else { Write-Host "$name configured" }
    }
} catch { Write-Warning "Could not check OAuth settings at $api" }
