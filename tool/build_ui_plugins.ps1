param(
    [string]$OutputDirectory = ''
)
$ErrorActionPreference = 'Stop'

function Get-UiPluginSha256([string]$Path) {
    $stream = [IO.File]::OpenRead($Path)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-', '').ToLowerInvariant() }
    finally { $sha.Dispose(); $stream.Dispose() }
}

$projectRoot = Split-Path -Parent $PSScriptRoot
if (-not $OutputDirectory) {
    $OutputDirectory = Join-Path $projectRoot 'build/ui-plugins/bundle'
}
$OutputDirectory = [IO.Path]::GetFullPath($OutputDirectory)

Push-Location -LiteralPath $projectRoot
try {
    $specs = @(
        @{
            Kind = 'layout'
            Manifest = 'plugins/layout_zen/Cargo.toml'
            Descriptor = 'plugins/layout_zen/layout.json'
            Wasm = 'build/first-party-plugins/wasm32-unknown-unknown/release/morrow_layout_zen.wasm'
            Prefix = 'morrow-layout-zen'
        },
        @{
            Kind = 'effect'
            Manifest = 'plugins/effect_eco_glass/Cargo.toml'
            Descriptor = 'plugins/effect_eco_glass/effect.json'
            Wasm = 'build/first-party-plugins/wasm32-unknown-unknown/release/morrow_effect_eco_glass.wasm'
            Prefix = 'morrow-effect-eco-glass'
        }
    )

    foreach ($spec in $specs) {
        & cargo build --locked --release --manifest-path $spec.Manifest --target wasm32-unknown-unknown --target-dir build/first-party-plugins
        if ($LASTEXITCODE -ne 0) { throw "UI plugin wasm build failed: $($spec.Manifest)" }
    }

    & cargo build --locked --release --manifest-path workbench_host/Cargo.toml --target-dir build/workbench-host --example package_ui_plugin
    if ($LASTEXITCODE -ne 0) { throw 'UI plugin packager build failed' }

    New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
    $packager = Join-Path $projectRoot 'build/workbench-host/release/examples/package_ui_plugin.exe'

    foreach ($spec in $specs) {
        $desc = Get-Content -LiteralPath $spec.Descriptor -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($desc.version -notmatch '^[0-9]+\.[0-9]+\.[0-9]+$') {
            throw "Invalid UI plugin version in $($spec.Descriptor): $($desc.version)"
        }
        $destination = Join-Path $OutputDirectory "$($spec.Prefix)-$($desc.version).morrowplugin"
        & $packager $spec.Kind $spec.Wasm $spec.Descriptor $destination
        if ($LASTEXITCODE -ne 0) { throw "Packaging $($spec.Prefix) failed" }
        [pscustomobject]@{
            Algorithm = 'SHA256'
            Hash = Get-UiPluginSha256 $destination
            Path = $destination
        }
    }
} finally {
    Pop-Location
}
