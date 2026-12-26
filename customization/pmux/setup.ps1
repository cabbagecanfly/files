# Installs pmux, its config and the pm commands. Run it through setup.cmd, which starts it in PowerShell 7.
# Safe to rerun: it only replaces files that changed, and backs them up first.
$ErrorActionPreference = 'Stop'

if (-not (Get-Command psmux -ErrorAction SilentlyContinue)) {
    winget install --id marlocarlo.psmux --exact --source winget --accept-package-agreements --accept-source-agreements
    if ($LASTEXITCODE -ne 0) { Write-Host 'pmux could not be installed. See the error above.'; exit 1 }
}

# Update the commands where they already are. A new PC asks where to put them.
$current = Get-Command pmmenu.cmd -ErrorAction SilentlyContinue | Select-Object -First 1
$bin = if ($current) { Split-Path $current.Source }
while (-not $bin) {
    $default = "$env:USERPROFILE\.local\bin"
    $answer = "$(Read-Host "Folder for the pm commands (Enter for $default)")".Trim(' "') -replace '^~', $env:USERPROFILE
    if (-not $answer) { $bin = $default }
    elseif ([IO.Path]::IsPathFullyQualified($answer) -and $answer -notmatch ';') { $bin = [IO.Path]::GetFullPath($answer).TrimEnd('\') }
    else { Write-Host 'Please type a full path, like C:\Tools\bin' }
}

$files = [ordered]@{ 'psmux.conf' = "$env:USERPROFILE\.psmux.conf" }
foreach ($name in 'pm.cmd', 'pmls.cmd', 'pmnote.cmd', 'pmmenu.cmd') { $files[$name] = "$bin\$name" }

New-Item -ItemType Directory -Force $bin | Out-Null
$backup = "$env:USERPROFILE\.config\pmux-backups\$(Get-Date -Format yyyyMMdd-HHmmss)"
foreach ($name in $files.Keys) {
    $source = "$PSScriptRoot\$name"
    $dest = $files[$name]
    if (Test-Path $dest) {
        if ((Get-FileHash $source).Hash -eq (Get-FileHash $dest).Hash) { Write-Host "OK       $dest"; continue }
        New-Item -ItemType Directory -Force $backup | Out-Null
        Copy-Item $dest $backup
        Write-Host "UPDATE   $dest (old version in $backup)"
    } else {
        Write-Host "CREATE   $dest"
    }
    Copy-Item $source $dest
}

# The config runs pmmenu by name, so its folder has to be in PATH.
if (($env:Path -split ';').TrimEnd('\') -notcontains $bin) {
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    [Environment]::SetEnvironmentVariable('Path', "$userPath;$bin".TrimStart(';'), 'User')
    Write-Host "PATH     added $bin"
}

Write-Host "`nDone. Open a new terminal and run: pmux new -s 1"
