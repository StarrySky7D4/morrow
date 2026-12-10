#Requires -Version 7.4
param([string]$SourceDirectory)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$lockfile = Get-Content -Raw -LiteralPath (Join-Path $projectRoot 'pubspec.lock')
if ($lockfile -notmatch '(?m)^  media_kit_libs_android_video:\r?\n(?:    [^\r\n]*\r?\n)*?    version: "1\.3\.8"\r?$') {
    throw 'The media asset pins apply to media_kit_libs_android_video 1.3.8. Check the locked version first.'
}

# media_kit_libs_android_video 1.3.8 checks all four jars during Gradle
# configuration, including when the app builds a single ABI in offline mode.
$assets = @(
    @{ Name = 'default-arm64-v8a.jar'; Id = 300465119; Sha256 = '4363dfa5d3d415b91c1f16f6fb90c3fe59a77dfd3f9b824d2b24b492d6b09df9' }
    @{ Name = 'default-armeabi-v7a.jar'; Id = 300465118; Sha256 = '8ead114fc5a43348d89dc0eb8f41823e549b15115c29f73ee26973f973620995' }
    @{ Name = 'default-x86.jar'; Id = 300465120; Sha256 = '94c13cb6188b774710e5e487afff6e500c4af504df74b2494d7b12cf9be8a66a' }
    @{ Name = 'default-x86_64.jar'; Id = 300465116; Sha256 = '90268cd15f0766e07fb8e427388c621161177c9eb343c544f327bd63232bb236' }
)
$cacheDirectory = Join-Path $projectRoot 'build/media_kit_libs_android_video/v1.1.7'
New-Item -ItemType Directory -Force -Path $cacheDirectory | Out-Null

foreach ($asset in $assets) {
    $destination = Join-Path $cacheDirectory $asset.Name
    if ((Test-Path -LiteralPath $destination -PathType Leaf) -and
        (Get-FileHash -Algorithm SHA256 -LiteralPath $destination).Hash -eq $asset.Sha256) {
        Write-Output "Verified cached $($asset.Name)"
        continue
    }

    $temporary = Join-Path $cacheDirectory ([guid]::NewGuid().ToString() + '.part')
    try {
        if ($SourceDirectory) {
            Copy-Item -LiteralPath (Join-Path $SourceDirectory $asset.Name) -Destination $temporary
        } else {
            $endpoint = "repos/media-kit/libmpv-android-video-build/releases/assets/$($asset.Id)?download=1"
            & gh api --method GET -H 'Accept: application/octet-stream' $endpoint > $temporary
            if ($LASTEXITCODE -ne 0) {
                throw "GitHub Release API download failed for $($asset.Name) ($LASTEXITCODE)."
            }
        }
        if ((Get-FileHash -Algorithm SHA256 -LiteralPath $temporary).Hash -ne $asset.Sha256) {
            throw "SHA-256 mismatch for $($asset.Name)."
        }
        Move-Item -LiteralPath $temporary -Destination $destination -Force
        Write-Output "Verified and cached $($asset.Name)"
    } finally {
        if (Test-Path -LiteralPath $temporary) {
            Remove-Item -LiteralPath $temporary
        }
    }
}
