# Called by the Windows bundle build. Registry installation and grants belong to the workbench.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Push-Location -LiteralPath $root
try {
  $guests = 'build/first-party-plugins'
  $hostBuild = 'build/workbench-host'
  $bundle = Join-Path $root "$hostBuild/bundle"
  New-Item -ItemType Directory -Path $bundle -Force | Out-Null
  foreach ($plugin in 'codex_assist','http_forward') {
    & cargo build --locked --release --manifest-path "plugins/$plugin/Cargo.toml" --target wasm32-unknown-unknown --target-dir $guests
    if ($LASTEXITCODE -ne 0) {throw "Could not build $plugin"}
  }
  & cargo build --locked --release --manifest-path workbench_host/Cargo.toml --target-dir $hostBuild --example package_http_forward --example package_codex_assist
  if ($LASTEXITCODE -ne 0) {throw 'Could not build Codex package tools'}
  $modules = "$guests/wasm32-unknown-unknown/release"
  foreach ($item in @(
    @{tool='package_codex_assist'; module='morrow_codex_assist'; name='codex-assist'},
    @{tool='package_http_forward'; module='morrow_http_forward_plugin'; name='http-forward'}
  )) {
    $temporary = Join-Path $bundle ("$($item.name)-" + [guid]::NewGuid().ToString('N') + '.tmp')
    & "$hostBuild/release/examples/$($item.tool).exe" "$modules/$($item.module).wasm" $temporary
    if ($LASTEXITCODE -ne 0) {throw "Could not package $($item.name)"}
    $destination = Join-Path $bundle "$($item.name).morrowplugin"
    try {
      [IO.File]::Move($temporary, $destination)
    } catch [IO.IOException] {
      if (-not [IO.File]::Exists($destination)) { throw }
      [IO.File]::Replace($temporary, $destination, [System.Management.Automation.Language.NullString]::Value)
    }
  }
} finally {Pop-Location}
