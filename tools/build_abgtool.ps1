# Build tools/abgtool with the project's own Rust. Prints only errors.
$root = Split-Path $PSScriptRoot -Parent
$env:RUSTUP_HOME = "$root\tools\rust\rustup"; $env:CARGO_HOME = "$root\tools\rust\cargo"
Push-Location "$root\tools\abgtool"
$out = cmd /c "$root\tools\rust\cargo\bin\cargo.exe build --release 2>&1"
Pop-Location
$err = $out | Select-String '^error' -Context 0, 9 | Select-Object -First 5
if ($err) { $err | Out-String } else { 'build ok' }
