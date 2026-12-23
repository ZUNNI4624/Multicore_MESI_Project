$ErrorActionPreference = 'Stop'

if (-not (Get-Command yosys -ErrorAction SilentlyContinue)) {
    throw 'Yosys was not found on PATH. Install Yosys or add its executable directory to PATH, then rerun this script.'
}

New-Item -ItemType Directory -Force build | Out-Null
yosys -s scripts/synth_multicore_mesi.ys
if ($LASTEXITCODE -ne 0) {
    throw "Yosys failed with exit code $LASTEXITCODE."
}
