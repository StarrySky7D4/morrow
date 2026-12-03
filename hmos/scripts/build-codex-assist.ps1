$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$target = Join-Path $root '.build/codex-assist'
$module = Join-Path $target 'wasm32-unknown-unknown/release/morrow_codex_assist.wasm'
$archive = Join-Path $target 'codex-assist.morrowplugin'
$destination = Join-Path $root 'entry/src/main/resources/rawfile/codex-assist.morrowplugin'

cargo build --locked --release --manifest-path (Join-Path $root 'shared/plugins/codex_assist/Cargo.toml') --target wasm32-unknown-unknown --target-dir $target
if ($LASTEXITCODE -ne 0) { throw 'Could not build Codex assistant guest' }
cargo run --locked --manifest-path (Join-Path $root 'rust/Cargo.toml') --target-dir (Join-Path $root '.build/rust') --example package_codex_assist -- $module $archive
if ($LASTEXITCODE -ne 0) { throw 'Could not package Codex assistant guest' }
Copy-Item -LiteralPath $archive -Destination $destination -Force
