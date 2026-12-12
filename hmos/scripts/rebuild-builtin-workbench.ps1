# Rebuild the pinned Windows test.58 guest in a NEW scratch directory.
# Verified on Windows x64 with Rust 1.95.0 (wasm32-unknown-unknown + MSVC),
# capnp 1.4.0 and the crates.io cache for the two Cargo.lock files.
# Example: ./rebuild-builtin-workbench.ps1 -FlutterRepo C:/MorrowAndroid -Workspace D:/scratch/wb-01
# The script only reports the verified bundle. It never installs it in rust/bundles.
param(
  [string]$FlutterRepo = 'C:\MorrowAndroid',
  [Alias('OutputDirectory')][string]$Workspace = (Join-Path $PSScriptRoot "../.build/workbench-$([guid]::NewGuid().ToString('N'))")
)
$ErrorActionPreference = 'Stop'
$revision = 'fb901c5beeb2024ca0d0773667f943fe42e7c386'
$wasmSha = '5c75dcb23f968aa03c9e88411b4e79c7514d7c1f36acca34702e44c5cbd6c9be'
$packageSha = '669c73e9a7078083aed733fe809507d475482c82796710f6ebc095305f522999'
$repo = (Resolve-Path -LiteralPath $FlutterRepo).Path
$core = (Resolve-Path -LiteralPath "$PSScriptRoot/../shared/core/Cargo.toml").Path
$cargoHome = if ($env:CARGO_HOME) { (Resolve-Path -LiteralPath $env:CARGO_HOME).Path } else { Join-Path $HOME '.cargo' }
if (Test-Path -LiteralPath $Workspace) { throw "Choose a new workspace. Already exists: $Workspace" }
$work = (New-Item -ItemType Directory -Path $Workspace).FullName
$source = (New-Item -ItemType Directory -Path "$work/source").FullName
$temp = (New-Item -ItemType Directory -Path "$work/temp").FullName
$guest = Join-Path $work 'guest-target'
$native = Join-Path $work 'host-target'
$wasm = Join-Path $guest 'wasm32-unknown-unknown/release/morrow_workbench_plugin.wasm'
$bundle = Join-Path $work 'workbench.morrowplugin'

$saved = @{}
foreach ($name in 'TEMP','TMP','RUSTFLAGS','CARGO_ENCODED_RUSTFLAGS','CARGO_PROFILE_DEV_DEBUG','RUSTC_WRAPPER') {
  $saved[$name] = [Environment]::GetEnvironmentVariable($name)
}
Push-Location -LiteralPath $source
try {
  $env:TEMP = $env:TMP = $temp
  & git -C $repo -c core.autocrlf=false -c core.eol=lf archive --format=tar "--output=$work/test58.tar" $revision -- plugins/workbench sdk/rust workbench_host/src/bin/package.rs
  if ($LASTEXITCODE) { throw "Cannot export Windows test.58 from $repo at $revision" }
  & tar -xf "$work/test58.tar" -C $source
  if ($LASTEXITCODE) { throw 'Cannot extract the pinned guest and packager' }

  # The SDK is a path dependency outside the guest's Cargo workspace. Cargo
  # includes that absolute path in the metadata of both local crates. Pin the
  # two IDs from the reference build, leaving all registry metadata untouched.
  @'
use std::{env, process::{Command, ExitCode}};
fn main() -> ExitCode {
    let mut args = env::args_os().skip(1);
    let rustc = args.next().unwrap();
    let mut flags: Vec<_> = args.collect();
    let metadata = flags.windows(2).find_map(|pair| {
        if pair[0] != "--crate-name" { return None; }
        match pair[1].to_str()? {
            "morrow_plugin_sdk" => Some("metadata=d819bbf673cc7714"),
            "morrow_workbench_plugin" => Some("metadata=6a7f3fe3ee00ebb1"),
            _ => None,
        }
    });
    if let Some(id) = metadata {
        for value in &mut flags {
            if value.to_string_lossy().starts_with("metadata=") { *value = id.into(); }
        }
    }
    let status = Command::new(rustc).args(flags).status().unwrap();
    if status.success() { ExitCode::SUCCESS } else { ExitCode::FAILURE }
}
'@ | Set-Content -LiteralPath "$work/pin_metadata.rs" -Encoding ascii
  & rustc --edition=2024 "$work/pin_metadata.rs" -o "$work/pin_metadata.exe"
  if ($LASTEXITCODE) { throw 'Cannot build the guest metadata wrapper' }
  $env:RUSTC_WRAPPER = Join-Path $work 'pin_metadata.exe'
  # Rust embeds absolute source paths in panic locations even in stripped Wasm.
  $env:RUSTFLAGS = $null
  $env:CARGO_ENCODED_RUSTFLAGS = "--remap-path-prefix=$work=/morrow/test.58$([char]31)--remap-path-prefix=$cargoHome=/cargo"
  & cargo build --locked --offline --release --manifest-path plugins/workbench/Cargo.toml --target wasm32-unknown-unknown --target-dir $guest
  if ($LASTEXITCODE) { throw 'Workbench Wasm build failed' }
  $actual = (Get-FileHash -LiteralPath $wasm -Algorithm SHA256).Hash
  if ($actual -ne $wasmSha) { throw "Unexpected guest SHA256 $actual. Check Rust, capnp and the Cargo registry source." }

  # Link the original package.rs directly to the two locked rlibs. This avoids
  # resolving a new Cargo workspace or building the Windows application host.
  $env:RUSTC_WRAPPER = $null
  $env:CARGO_ENCODED_RUSTFLAGS = $null
  $env:CARGO_PROFILE_DEV_DEBUG = '0'
  & cargo build --locked --offline --lib --manifest-path $core --target-dir $native
  if ($LASTEXITCODE) { throw 'HMOS shared core build failed' }
  & cargo build --locked --offline --lib --no-default-features --manifest-path plugins/workbench/Cargo.toml --target-dir $native
  if ($LASTEXITCODE) { throw 'Native workbench library build failed' }
  & rustc --edition=2024 workbench_host/src/bin/package.rs -L "dependency=$native/debug/deps" `
    --extern "morrow_core=$native/debug/libmorrow_core.rlib" `
    --extern "morrow_workbench_plugin=$native/debug/libmorrow_workbench_plugin.rlib" -o "$native/package.exe"
  if ($LASTEXITCODE) { throw 'Windows test.58 packager build failed' }
  & "$native/package.exe" $wasm $bundle | Out-Host
  if ($LASTEXITCODE) { throw 'Workbench packaging or catalog round-trip failed' }
  $result = Get-FileHash -LiteralPath $bundle -Algorithm SHA256
  if ($result.Hash -ne $packageSha) { throw "Unexpected package SHA256 $($result.Hash)" }
  Write-Host "SHA256 $($result.Hash)"
  Write-Output $result.Path
} finally {
  Pop-Location
  foreach ($name in $saved.Keys) {
    if ($null -eq $saved[$name]) {
      Remove-Item -LiteralPath "Env:$name" -ErrorAction SilentlyContinue
    } else {
      [Environment]::SetEnvironmentVariable($name, $saved[$name], 'Process')
    }
  }
}
