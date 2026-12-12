# Run the ARM64 workbench qualification on a fresh Android Emulator.
# The two launches share the app's own synthetic library. Never clear user data.
param(
    [Parameter(Mandatory)][ValidatePattern('^emulator-[0-9]+$')][string]$Serial,
    [Parameter(Mandatory)][string]$Apk,
    [Parameter(Mandatory)][ValidateSet(4096, 16384)][int]$PageSize,
    [string]$AndroidSdk = $env:ANDROID_HOME
)
$ErrorActionPreference = 'Stop'
if (-not $AndroidSdk) { $AndroidSdk = $env:ANDROID_SDK_ROOT }
if (-not $AndroidSdk) { $AndroidSdk = Join-Path $env:LOCALAPPDATA 'Android/Sdk' }
$adb = Join-Path $AndroidSdk 'platform-tools/adb.exe'
$buildTools = Join-Path $AndroidSdk 'build-tools/36.0.0'
$package = 'dev.starrysky7d4.daemon.preview'
$component = "$package/dev.morrow.morrow_studio.MainActivity"

function Invoke-EmulatorAdb {
    $output = & $adb -s $Serial @args
    if ($LASTEXITCODE -ne 0) { throw "ADB failed on $Serial ($LASTEXITCODE). $output" }
    return $output
}

$Apk = (Resolve-Path -LiteralPath $Apk).Path
if ($Apk -notlike '*-android-arm64-debug-rust-core-workbench-preview-audit-qualification.apk') {
    throw 'Use the output of build_android.ps1 -Architecture android-arm64 -WithRustCore -AndroidWorkbench -AuditQualification.'
}
$sha = (Get-FileHash -LiteralPath $Apk -Algorithm SHA256).Hash.ToLowerInvariant()
if ((Get-Content -LiteralPath "$Apk.sha256" -Raw).Trim() -ne "$sha  $(Split-Path $Apk -Leaf)") {
    throw 'APK checksum or filename differs from the build receipt.'
}
$badging = & "$buildTools/aapt.exe" dump badging $Apk
if ($LASTEXITCODE -ne 0 -or -not ($badging -like "package: name='$package' *") -or
    $badging -notcontains 'application-debuggable' -or $badging -notcontains "native-code: 'arm64-v8a'") {
    throw 'Expected the ARM64 debug preview package.'
}
& "$buildTools/zipalign.exe" -c -P 16 4 $Apk
if ($LASTEXITCODE -ne 0) { throw 'APK ZIP alignment check failed.' }

if ((Invoke-EmulatorAdb shell getprop ro.kernel.qemu) -ne '1' -or
    (Invoke-EmulatorAdb shell getprop sys.boot_completed) -ne '1') {
    throw 'Select a fully booted Android Emulator.'
}
$actual = Invoke-EmulatorAdb shell getconf PAGE_SIZE
if ($actual -ne "$PageSize") { throw "Expected $PageSize bytes per page, observed $actual." }
$avd = Invoke-EmulatorAdb shell getprop ro.boot.qemu.avd_name
$sdk = Invoke-EmulatorAdb shell getprop ro.build.version.sdk
$cpu = Invoke-EmulatorAdb shell getprop ro.product.cpu.abi
$bridge = Invoke-EmulatorAdb shell getprop ro.dalvik.vm.native.bridge
Write-Output "$Serial $avd API $sdk CPU $cpu bridge $bridge page size $actual APK SHA256 $sha"
if (Invoke-EmulatorAdb shell pm list packages -u $package) {
    throw "Use a fresh AVD. Preserving the existing $package installation."
}
Invoke-EmulatorAdb install -R --abi arm64-v8a $Apk
$info = Invoke-EmulatorAdb shell dumpsys package $package
if (-not ($info -match 'primaryCpuAbi=arm64-v8a')) { throw 'Android did not select ARM64.' }
$info | Select-String 'primaryCpuAbi=|versionName=|pageSizeCompat=' | ForEach-Object Line
$owner = Invoke-EmulatorAdb shell pm list packages -U $package
if ($owner -notmatch "^package:$([regex]::Escape($package)) uid:(\d+)$") { throw 'Missing package UID.' }
$ownerUid = $Matches[1]

$checks = @(
    'bundled Rust core ABI', 'audited attachment bytes', 'versioned editor and TaskId upgrade',
    'legacy card copy and retry', 'isolated Codex card transforms', 'protected credential lifecycle',
    'endpoint approval lifecycle', 'authorized HTTP and live SSE', 'HTTP limits and deadline',
    'isolated studio lyrics'
)
$previous = $null
foreach ($stage in 'created', 'reopened') {
    # Use the emulator clock and a PID filter. Old logcat entries cannot satisfy a later launch.
    $start = Invoke-EmulatorAdb shell date '+%s.%3N'
    Invoke-EmulatorAdb shell am start -S -n $component
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $processId = $null
    $lines = @()
    do {
        Start-Sleep -Seconds 2
        $current = (& $adb -s $Serial shell pidof $package) -join ''
        if ($processId -and $processId -ne $current) { throw "Process $processId exited during $stage." }
        if ($current -notmatch '^\d+$' -or $current -eq $previous) { continue }
        $processId = $current
        $lines = Invoke-EmulatorAdb logcat -d -T $start --pid=$processId -s flutter MorrowAndroidRunner AndroidRuntime
        if ($lines -match 'Morrow Android workbench:|Isolated workbench task failed|FATAL EXCEPTION') { break }
        if ($lines -match "Morrow Android audited card writes $stage and verified") { break }
    } while ($timer.Elapsed.TotalSeconds -lt 420)
    $lines | Where-Object { $_ -match 'Morrow Android|MorrowAndroidRunner|AndroidRuntime' }
    if ($lines -match 'Morrow Android workbench:|Isolated workbench task failed|FATAL EXCEPTION' -or
        -not ($lines -match "Morrow Android audited card writes $stage and verified")) {
        throw "Qualification failed or timed out during $stage in process $processId."
    }
    foreach ($check in $checks) {
        if (-not ($lines -match "Morrow Android $check verified")) { throw "Missing $check during $stage." }
    }
    $tasks = $lines | Where-Object { $_ -match 'Workbench task completed with host UID' }
    if (-not $tasks) { throw "No isolated task completed during $stage." }
    foreach ($task in $tasks) {
        if ($task -notmatch "host UID $ownerUid and isolated UID (\d+)" -or $Matches[1] -eq $ownerUid) {
            throw "Unexpected runner identity during $stage."
        }
    }
    $previous = $processId
    Write-Output "ARM64 qualification $stage passed in process $processId."
}
