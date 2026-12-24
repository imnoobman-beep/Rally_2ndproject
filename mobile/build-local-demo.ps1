[CmdletBinding(DefaultParameterSetName='Https')]
param(
    [Parameter(Mandatory=$true, ParameterSetName='Local')][ipaddress]$ServerIP,
    [Parameter(ParameterSetName='Https')][uri]$ApiBaseUrl,
    [string]$KakaoKey = $env:RALLY_KAKAO_NATIVE_KEY,
    [string]$NaverClientId = $env:RALLY_NAVER_CLIENT_ID,
    [string]$GoogleAndroidClientId = $env:RALLY_GOOGLE_ANDROID_CLIENT_ID
)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
# Shared server address and public app identifiers. Change the server in rally-app.json only.
$app = Get-Content rally-app.json -Raw | ConvertFrom-Json
if (!$KakaoKey) { $KakaoKey = $app.RALLY_KAKAO_NATIVE_KEY }
if (!$NaverClientId) { $NaverClientId = $app.RALLY_NAVER_CLIENT_ID }
if (!$ApiBaseUrl) { $ApiBaseUrl = $app.RALLY_API_BASE_URL }
# Certificate registered in the Kakao, Naver and Google consoles.
$registeredSha1 = 'aefe7e26bf8a0bfc428cdd90a9d872c06f56d193'
$registeredSha256 = 'eef427739f6eb08e155e9639d36564796c731b0e820335752ffbaa65edf96af5'
if ($KakaoKey -notmatch '^[0-9a-fA-F]{32}$') { throw 'Provide the Kakao native app key using -KakaoKey.' }
if ($PSCmdlet.ParameterSetName -eq 'Https') {
    if (!$ApiBaseUrl.IsAbsoluteUri -or $ApiBaseUrl.Scheme -ne 'https' -or
        $ApiBaseUrl.UserInfo -or $ApiBaseUrl.Query -or $ApiBaseUrl.Fragment) {
        throw 'Provide an HTTPS API base URL, for example https://example.com/rally-mvc/api.'
    }
    $api = $ApiBaseUrl.AbsoluteUri.TrimEnd('/')
} else {
    $api = "http://$($ServerIP.IPAddressToString):8080/rally-mvc/api"
}
# The Android build needs Java 17 or newer. Use an installed one for this build only.
function Get-JavaMajor([string]$jdk) {
    $release = Join-Path $jdk 'release'
    if ($jdk -and (Test-Path $release) -and ((Get-Content $release -Raw) -match 'JAVA_VERSION="(\d+)')) { return [int]$Matches[1] }
    return 0
}
$jdk = $env:JAVA_HOME
if ((Get-JavaMajor $jdk) -lt 17) {
    $jdk = Get-ChildItem "$env:ProgramFiles\Java\*", "$env:ProgramFiles\Eclipse Adoptium\*", "$env:ProgramFiles\Microsoft\jdk*" -Directory -ErrorAction SilentlyContinue |
        Where-Object { (Get-JavaMajor $_.FullName) -in 17, 21 } | Select-Object -First 1 -ExpandProperty FullName
    if (!$jdk) { throw 'Install JDK 17 or 21 to build the APK.' }
}
$previousJava = $env:JAVA_HOME
$previous = $env:RALLY_LOCAL_DEMO_SIGNING
try {
    $env:JAVA_HOME = $jdk
    $env:RALLY_LOCAL_DEMO_SIGNING = 'true'
    $buildArgs = @(
        'build', 'apk', '--release',
        "--dart-define=RALLY_API_BASE_URL=$api",
        "--dart-define=RALLY_KAKAO_NATIVE_KEY=$KakaoKey",
        "--dart-define=RALLY_NAVER_CLIENT_ID=$NaverClientId",
        "--dart-define=RALLY_GOOGLE_ANDROID_CLIENT_ID=$GoogleAndroidClientId"
    )
    flutter @buildArgs
    if ($LASTEXITCODE -ne 0) { throw 'Flutter build failed.' }
} finally {
    $env:RALLY_LOCAL_DEMO_SIGNING = $previous
    $env:JAVA_HOME = $previousJava
}
$apk = (Resolve-Path 'build\app\outputs\flutter-apk\app-release.apk').Path
$sdk = (Get-Content android\local.properties | Where-Object { $_ -match '^sdk.dir=' } | Select-Object -First 1) -replace '^sdk.dir=', ''
$sdk = $sdk.Replace('\\','\').Replace('\:',':')
$signer = Get-ChildItem "$sdk\build-tools\*\apksigner.bat" | Sort-Object FullName -Descending | Select-Object -First 1
if (!$signer) { throw 'Install Android SDK Build Tools to check signing.' }
$cert = & $signer.FullName verify --print-certs $apk
if ($LASTEXITCODE -ne 0) { throw 'APK signature verification failed.' }
$cert | Where-Object { $_ -match 'certificate SHA-(1|256) digest' }
if (!($cert -match "SHA-1 digest: $registeredSha1") -or !($cert -match "SHA-256 digest: $registeredSha256")) {
    throw 'This APK is signed with a key that is not registered for social login. Build on the PC that holds the registered debug.keystore, or register this certificate in the Kakao, Naver and Google consoles.'
}
Write-Host "Verified demo APK: $apk"
try {
    $keys = Invoke-RestMethod "$api/members/oauth/keys" -TimeoutSec 8
    foreach ($name in @('naver','googleAndroid')) {
        if ([string]::IsNullOrWhiteSpace($keys.$name)) { Write-Warning "Missing server setting: $name" }
        else { Write-Host "$name configured" }
    }
    if ($NaverClientId -and $keys.naver -ne $NaverClientId) {
        Write-Warning 'NAVER_LOGIN_ID on the server does not match the APK client ID.'
    }
    if ($GoogleAndroidClientId -and $keys.googleAndroid -eq $GoogleAndroidClientId) {
        Write-Warning 'Google serverClientId requires a Web OAuth client ID, not the Android OAuth client ID.'
    }
} catch { Write-Warning "Could not check OAuth settings at $api" }
