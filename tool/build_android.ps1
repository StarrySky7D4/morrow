param(
    [string]$AndroidSdk = $env:ANDROID_HOME,
    [string]$Jdk = $env:JAVA_HOME,
    [ValidateSet('android-arm64', 'android-arm', 'android-x64')]
    [string]$Architecture = 'android-arm64',
    [switch]$Release,
    [string]$Flutter = 'flutter',
    [string[]]$GradleInitScript,
    [switch]$Offline,
    [switch]$DisableKotlinIncremental,
    [switch]$WithRustCore,
    [switch]$AndroidWorkbench,
    [switch]$AuditQualification,
    [string]$OutputDirectory = 'dist'
)
$ErrorActionPreference = 'Stop'
if ($AuditQualification -and (-not $WithRustCore -or $Release)) {
    throw '-AuditQualification requires a -WithRustCore debug build.'
}
if ($AndroidWorkbench -and -not $WithRustCore) {
    throw '-AndroidWorkbench requires -WithRustCore.'
}
$projectDirectory = Split-Path $PSScriptRoot -Parent
$environmentNames = 'JAVA_TOOL_OPTIONS', 'JAVA_HOME', 'PATH', 'ANDROID_HOME', 'ANDROID_SDK_ROOT'
$previousEnvironment = @{}
foreach ($name in $environmentNames) {
    $previousEnvironment[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
}
Push-Location $projectDirectory
try {
    if (-not $Jdk) {
        $bundledJdk = Get-ChildItem -LiteralPath 'tool/vendor/java' -Directory -ErrorAction SilentlyContinue |
            Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'bin/java.exe') } |
            Select-Object -First 1
        if ($bundledJdk) { $Jdk = $bundledJdk.FullName }
    }
    if ($Jdk) {
        $env:JAVA_HOME = (Resolve-Path -LiteralPath $Jdk).Path
        $env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
    }
    if (-not $AndroidSdk) { $AndroidSdk = $env:ANDROID_SDK_ROOT }
    if (-not $AndroidSdk -and (Test-Path -LiteralPath "$PSScriptRoot/vendor/android-sdk/platform-tools/adb.exe")) {
        $AndroidSdk = "$PSScriptRoot/vendor/android-sdk"
    }
    if (-not $AndroidSdk -and $env:LOCALAPPDATA) {
        $AndroidSdk = Join-Path $env:LOCALAPPDATA 'Android/Sdk'
    }
    if (-not $AndroidSdk -or -not (Test-Path -LiteralPath $AndroidSdk)) {
        throw 'Android SDK missing. Install SDK 36 and pass -AndroidSdk <path>. See docs/ANDROID.md.'
    }
    $env:ANDROID_HOME = (Resolve-Path -LiteralPath $AndroidSdk).Path
    $env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
    if ($Release -and -not (Test-Path -LiteralPath 'android/key.properties')) {
        throw 'Release signing requires android/key.properties. Omit -Release for a debug preview.'
    }
    # Avoid the Windows AF_UNIX failure observed with the default Java temp path.
    # JAVA_TOOL_OPTIONS reaches both the Gradle client and its daemon process.
    if ($env:JAVA_TOOL_OPTIONS -notmatch 'jdk\.net\.unixdomain\.tmpdir=') {
        $javaSocketDirectory = Join-Path $projectDirectory 'build/android-env-check'
        New-Item -ItemType Directory -Force -Path $javaSocketDirectory | Out-Null
        $socketOption = '-Djdk.net.unixdomain.tmpdir="' + $javaSocketDirectory + '"'
        $env:JAVA_TOOL_OPTIONS = ($env:JAVA_TOOL_OPTIONS + ' ' + $socketOption).Trim()
    }
    $mode = if ($Release) { 'release' } else { 'debug' }
    $entrypoint = if ($WithRustCore) { 'lib/main_android_core.dart' } else { 'lib/main.dart' }
    $flutterArgs = 'build', 'apk', "--$mode", '--target-platform', $Architecture, '--split-per-abi', '--target', $entrypoint
    if ($GradleInitScript -or $Offline -or $DisableKotlinIncremental -or $WithRustCore) {
        $gradleArgs = @('-p', 'android')
        foreach ($script in $GradleInitScript) {
            $gradleArgs += '--init-script', (Resolve-Path -LiteralPath $script).Path
        }
        if ($Offline) {
            & $Flutter --no-version-check pub get --offline
            if ($LASTEXITCODE -ne 0) { throw "Offline Dart dependency resolution failed ($LASTEXITCODE)." }
            $flutterArgs = @('--no-version-check') + $flutterArgs + '--no-pub'
            $gradleArgs += '--offline'
        }
        if ($DisableKotlinIncremental) { $gradleArgs += '-Pkotlin.incremental=false' }
        $defines = @()
        if ($AuditQualification) {
            $defines += 'MORROW_ANDROID_AUDIT_QUALIFICATION=true'
            $gradleArgs += '-PmorrowAuditQualification=true'
        }
        if ($AndroidWorkbench) {
            $defines += 'MORROW_ANDROID_WORKBENCH=true'
            $gradleArgs += '-PmorrowAndroidWorkbench=true'
        }
        foreach ($define in $defines) {
            $flutterArgs += "--dart-define=$define"
        }
        if ($defines.Count) {
            $encodedDefines = $defines | ForEach-Object { [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($_)) }
            $gradleArgs += "-Pdart-defines=$($encodedDefines -join ',')"
        }

        # Let Flutter write the SDK paths, plugin metadata and version before Gradle runs.
        & $Flutter @flutterArgs --config-only
        if ($LASTEXITCODE -ne 0) { throw "Flutter Android configuration failed ($LASTEXITCODE)." }
        $treeShakeIcons = $Release.IsPresent.ToString().ToLowerInvariant()
        $task = if ($Release) { ':app:assembleRelease' } else { ':app:assembleDebug' }
        $gradleArgs += "-Ptarget-platform=$Architecture", '-Psplit-per-abi=true', "-Ptarget=$entrypoint",
            '-Pbase-application-name=android.app.Application', '-Pdart-obfuscation=false',
            '-Ptrack-widget-creation=true', "-Ptree-shake-icons=$treeShakeIcons", $task
        & ./android/gradlew.bat @gradleArgs
    } else {
        & $Flutter @flutterArgs
    }
    if ($LASTEXITCODE -ne 0) { throw "Android build failed ($LASTEXITCODE)." }
    $versionLine = Get-Content -LiteralPath pubspec.yaml | Where-Object { $_ -match '^version:' }
    $version = (($versionLine -split ':', 2)[1].Trim() -split '\+')[0]
    New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
    $feature = if ($WithRustCore) { '-rust-core' } else { '' }
    if ($AndroidWorkbench) { $feature += '-workbench-preview' }
    if ($AuditQualification) { $feature += '-audit-qualification' }
    $destination = Join-Path $OutputDirectory "morrow-$version-$Architecture-$mode$feature.apk"
    $abi = @{'android-arm64'='arm64-v8a'; 'android-arm'='armeabi-v7a'; 'android-x64'='x86_64'}[$Architecture]
    Copy-Item -LiteralPath "build/app/outputs/flutter-apk/app-$abi-$mode.apk" -Destination $destination
    $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $destination).Hash.ToLowerInvariant()
    "$hash  $(Split-Path $destination -Leaf)" | Set-Content -Encoding ascii -LiteralPath "$destination.sha256"
    Write-Output "APK: $destination"
    Write-Output "SHA256: $hash"
} finally {
    foreach ($name in $environmentNames) {
        if ($null -eq $previousEnvironment[$name]) {
            Remove-Item -LiteralPath "Env:$name" -ErrorAction SilentlyContinue
        } else {
            [Environment]::SetEnvironmentVariable($name, $previousEnvironment[$name], 'Process')
        }
    }
    Pop-Location
}
