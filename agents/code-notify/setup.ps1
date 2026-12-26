# Sets up a new Windows PC: installs missing tools, runs install.py, asks for the Discord webhook.
# Run it through setup.cmd, which starts it in PowerShell 7. Safe to rerun: anything already set up is skipped.

function Update-Path {
    # New installs only show up in the saved PATH, not in this window. The saved PATH goes first
    # so that a new Python wins over the fake python.exe that ships with Windows.
    $env:Path = @([Environment]::GetEnvironmentVariable('Path', 'Machine'),
        [Environment]::GetEnvironmentVariable('Path', 'User'), $env:Path) -join ';'
}

function Test-Tool([string]$Command) {
    $found = Get-Command $Command -CommandType Application, ExternalScript -ErrorAction SilentlyContinue
    if (-not $found) { return $false }
    if ($Command -ne 'python') { return $true }
    # Windows ships a fake python.exe that only opens the Store, so check that it really runs.
    & python -c 'import sys; sys.exit(sys.version_info < (3, 9))' *> $null
    return $LASTEXITCODE -eq 0
}

$tools = [ordered]@{
    git    = 'Git.Git'
    node   = 'OpenJS.NodeJS.LTS'
    python = 'Python.Python.3.14'
    claude = 'Anthropic.ClaudeCode'
    codex  = 'OpenAI.Codex'
}
foreach ($command in $tools.Keys) {
    if (Test-Tool $command) { Write-Host "OK       $command"; continue }
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        Write-Host 'winget is missing. Install "App Installer" from the Microsoft Store, then run this again.'
        exit 1
    }
    Write-Host "INSTALL  $command ($($tools[$command]))"
    winget install --id $tools[$command] --exact --source winget --accept-package-agreements --accept-source-agreements
    Update-Path
    if (-not (Test-Tool $command)) {
        Write-Host "$command is still not available. Open a new window and run this again. If that fails, install it yourself."
        exit 1
    }
}

# The installer skips an agent whose folder does not exist yet.
$codexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { "$env:USERPROFILE\.codex" }
foreach ($agent in @(@('claude', "$env:USERPROFILE\.claude"), @('codex', $codexHome))) {
    if (-not (Test-Path $agent[1])) {
        Read-Host "Open a new terminal, run '$($agent[0])' and log in. Then press Enter here (or just Enter to skip it)" | Out-Null
    }
}

Write-Host ''
& python "$PSScriptRoot\install.py" --apply
if ($LASTEXITCODE -ne 0) { Write-Host 'The installer failed. See the error above.'; exit 1 }

$channelsFile = "$env:USERPROFILE\.config\code-notify\channels.json"
$config = Get-Content $channelsFile -Raw | ConvertFrom-Json
if (-not @($config.channels | Where-Object { $_.url }).Count) {
    $url = (Read-Host "`nPaste your Discord webhook URL (or press Enter to do it later)").Trim()
    if ($url -match '^https://(\w+\.)?discord(app)?\.com/api/webhooks/\d+/[\w-]+$') {
        $config.channels[0].url = $url
        $config | ConvertTo-Json -Depth 10 | Set-Content $channelsFile -Encoding UTF8
        Write-Host 'Webhook saved on this PC only.'
    } elseif ($url) {
        Write-Host "That is not a Discord webhook URL, so it was not saved. Run this again, or edit $channelsFile"
    }
}

Write-Host "`nDone. Restart Claude Code and Codex. In Codex, run /hooks and trust the new hooks."
