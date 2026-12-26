# Sets up the multimedia toolkit and its skill for Claude and Codex. Run it through setup.cmd, which starts it in PowerShell 7.
# Safe to rerun: it skips finished downloads, only replaces files that changed, and backs them up first.
$ErrorActionPreference = 'Stop'

$whisperUrl = 'https://github.com/ggml-org/whisper.cpp/releases/download/b5907/whisper-bin-win-cuda-12.4.0-x64.zip'
$whisperHash = '34f872ce724ca1ff0a4afca481853e5ee74250f8cb22153e499f953562846039'
$modelUrl = 'https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-large-v3-turbo.bin'
$modelHash = '1fc70f774d38eb169993ac391eea357ef47c88757ef72ee5943879b7e8e2bc69'

function Stop-Setup($message) { Write-Host $message; exit 1 }

function Install-App($id) {
    winget install --id $id --exact --source winget --accept-package-agreements --accept-source-agreements
    if ($LASTEXITCODE -ne 0) { Stop-Setup "$id could not be installed. See the error above." }
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User') + ";$env:Path"
}

function Save-Download($url, $hash, $dest) {
    Write-Host "DOWNLOAD $dest"
    & "$env:SystemRoot\System32\curl.exe" -fL --retry 3 -o "$dest.partial" $url
    if ($LASTEXITCODE -ne 0) { Stop-Setup 'The download failed. Run this again.' }
    if ((Get-FileHash "$dest.partial").Hash -ne $hash) {
        Remove-Item "$dest.partial"
        Stop-Setup 'The download does not match its expected checksum, so it was removed. Run this again.'
    }
    Move-Item -Force "$dest.partial" $dest
}

$backup = "$env:USERPROFILE\.config\multimedia-backups\$(Get-Date -Format yyyyMMdd-HHmmss)"
function Write-IfChanged($text, $dest) {
    if (Test-Path $dest) {
        if ([IO.File]::ReadAllText($dest) -ceq $text) { Write-Host "OK       $dest"; return }
        $saved = "$backup\$($dest -replace ':')"
        New-Item -ItemType Directory -Force (Split-Path $saved) | Out-Null
        Copy-Item $dest $saved
        Write-Host "UPDATE   $dest (old version in $backup)"
    } else {
        New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
        Write-Host "CREATE   $dest"
    }
    [IO.File]::WriteAllText($dest, $text)
}

function Read-Folder($what, $default) {
    while ($true) {
        $answer = "$(Read-Host "Folder for $what (Enter for $default)")".Trim(' "') -replace '^~', $env:USERPROFILE
        if (-not $answer) { return $default }
        if ([IO.Path]::IsPathFullyQualified($answer) -and $answer -notmatch ';') { return [IO.Path]::GetFullPath($answer).TrimEnd('\') }
        Write-Host 'Please type a full path, like D:\Tools\Multimedia'
    }
}

# An existing transcribe command says where everything already is. A new PC asks.
$current = Get-Command transcribe.cmd -ErrorAction SilentlyContinue | Select-Object -First 1
if ($current -and [IO.File]::ReadAllText($current.Source) -match '"([^"]+)\\transcribe\.py"' -and (Test-Path "$($Matches[1])\transcribe.py")) {
    $toolkit = $Matches[1]
} else {
    $toolkit = Read-Folder 'the toolkit, needs about 4 GB' "$env:USERPROFILE\Multimedia"
}
$bin = if ($current) { Split-Path $current.Source } else { Read-Folder 'the transcribe command' "$env:USERPROFILE\.local\bin" }
Write-Host "TOOLKIT  $toolkit`nCOMMAND  $bin"

if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) { Install-App Gyan.FFmpeg }

New-Item -ItemType Directory -Force "$toolkit\models" | Out-Null
$python = "$toolkit\audio-env\Scripts\python.exe"
if (-not (Test-Path $python)) {
    # The pinned audio packages were tested on Python 3.12.
    $has312 = (Get-Command py -ErrorAction SilentlyContinue) -and $(py -3.12 -c 'print(1)' 2>$null)
    if (-not $has312) { Install-App Python.Python.3.12 }
    py -3.12 -m venv "$toolkit\audio-env"
    if ($LASTEXITCODE -ne 0) { Stop-Setup 'The Python environment could not be created. See the error above.' }
}
& $python -m pip install --quiet --disable-pip-version-check -r "$PSScriptRoot\audio-requirements.txt"
if ($LASTEXITCODE -ne 0) { Stop-Setup 'The audio packages could not be installed. See the error above.' }

# A leftover zip means unpacking was interrupted.
$zip = "$toolkit\whisper.zip"
if ((Test-Path $zip) -or -not (Test-Path "$toolkit\whisper\Release\whisper-cli.exe")) {
    if (-not (Test-Path $zip)) { Save-Download $whisperUrl $whisperHash $zip }
    New-Item -ItemType Directory -Force "$toolkit\whisper" | Out-Null
    & "$env:SystemRoot\System32\tar.exe" -xf $zip -C "$toolkit\whisper"
    if ($LASTEXITCODE -ne 0) { Stop-Setup "Whisper could not be unpacked. Delete $zip and run this again." }
    Remove-Item $zip
}
$model = "$toolkit\models\ggml-large-v3-turbo.bin"
if (-not (Test-Path $model)) { Save-Download $modelUrl $modelHash $model }

foreach ($name in 'transcribe.py', 'check-audio.py', 'README.md') {
    Write-IfChanged ([IO.File]::ReadAllText("$PSScriptRoot\$name")) "$toolkit\$name"
}

function Get-Filled($name) { [IO.File]::ReadAllText("$PSScriptRoot\$name").Replace('{{TOOLKIT}}', $toolkit) }
# shortcut: batch files don't read UTF-8, so the toolkit path can't have accents. Save it in the OEM code page if that is ever needed.
Write-IfChanged (Get-Filled 'transcribe.cmd') "$bin\transcribe.cmd"

# Claude and Codex each only look in their own folder.
foreach ($folder in '.claude', '.agents') {
    Write-IfChanged (Get-Filled 'SKILL.md') "$env:USERPROFILE\$folder\skills\local-multimedia\SKILL.md"
}

if (($env:Path -split ';').TrimEnd('\') -notcontains $bin) {
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    [Environment]::SetEnvironmentVariable('Path', "$userPath;$bin".TrimStart(';'), 'User')
    Write-Host "PATH     added $bin"
}

& $python "$toolkit\check-audio.py"
if ($LASTEXITCODE -ne 0) { Stop-Setup 'The audio check failed. See the error above.' }
Write-Host "`nDone. Open a new terminal and run: transcribe `"some video.mp4`""
