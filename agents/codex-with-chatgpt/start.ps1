param(
    [ValidateSet('start', 'pair', 'status', 'stop', 'unpair')]
    [string]$Command = 'start',

    # Defaults to the folder that contains this repo.
    [string]$Workspace = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
)

$cli = Join-Path $PSScriptRoot 'codex-with-chatgpt\bin\c2c.js'

if (!(Test-Path $Workspace -PathType Container)) {
    throw "Workspace not found: $Workspace"
}

if ($Command -eq 'start') {
    node $cli start -w $Workspace --tunnel --json
} else {
    node $cli $Command -w $Workspace
}
