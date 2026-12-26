# Code-Notify notification script
# Called by Claude Code, Codex, and Gemini hooks

param(
    [Parameter(Position=0)]
    [string]$HookType = "notification",

    [Parameter(Position=1)]
    [string]$ToolName = "claude",

    [Parameter(Position=2)]
    [string]$ProjectName = ""
)

$ClaudeHome = "$env:USERPROFILE\.claude"
$LogFile = "$ClaudeHome\logs\notifications.log"
$CodeNotifyConfigDir = "$env:USERPROFILE\.config\code-notify"
$ChannelsFile = "$CodeNotifyConfigDir\channels.json"

# Read hook data from stdin (Claude Code passes JSON with hook context)
$HookData = ""
try {
    if ([Console]::IsInputRedirected) {
        [Console]::InputEncoding = [System.Text.Encoding]::UTF8
        $HookData = [Console]::In.ReadToEnd()
    }
} catch {
    $HookData = ""
}

function Get-JsonStringValue {
    param(
        [string]$Json,
        [string]$Key
    )

    if (-not $Json) {
        return ""
    }

    try {
        $parsed = $Json | ConvertFrom-Json -ErrorAction Stop
    } catch {
        return ""
    }

    $value = $parsed.PSObject.Properties[$Key].Value
    if ($value -is [string]) {
        return $value
    }

    return ""
}

function Get-CodexHookType {
    param([string]$Payload)

    $payloadType = (Get-JsonStringValue -Json $Payload -Key "type").ToLowerInvariant()

    if ($payloadType -eq "agent-turn-complete") {
        return "stop"
    }

    if ($payloadType -match 'request_permissions|permission|approval|elicitation|prompt') {
        return "notification"
    }

    if ($payloadType -match 'error|failed') {
        return "error"
    }

    if ($Payload -match 'last-assistant-message') {
        return "stop"
    }

    if ($Payload -match 'request_permissions|approval|permission') {
        return "notification"
    }

    return "stop"
}

function Get-CodexProjectName {
    param([string]$Payload)

    $payloadCwd = Get-JsonStringValue -Json $Payload -Key "cwd"
    if ($payloadCwd) {
        return Split-Path $payloadCwd -Leaf
    }

    return Split-Path (Get-Location) -Leaf
}

if ($HookType -eq "codex") {
    $ToolName = "codex"
    $HookData = $ProjectName
    $HookType = Get-CodexHookType -Payload $HookData
    $ProjectName = Get-CodexProjectName -Payload $HookData
}

function Get-ToolDisplayName {
    param([string]$Tool = "claude")

    switch ($Tool.ToLower()) {
        "codex" { return "Codex" }
        "gemini" { return "Gemini" }
        default { return "Claude Code" }
    }
}

$ToolDisplay = Get-ToolDisplayName $ToolName

$NotificationStateDir = "$ClaudeHome\notifications\state"

try {
    if ($env:CODE_NOTIFY_STOP_RATE_LIMIT_SECONDS) { $StopRateLimitSeconds = [int]$env:CODE_NOTIFY_STOP_RATE_LIMIT_SECONDS } else { $StopRateLimitSeconds = 10 }
} catch {
    $StopRateLimitSeconds = 10
}

try {
    $NotificationRateLimitSeconds = [int]($env:CODE_NOTIFY_NOTIFICATION_RATE_LIMIT_SECONDS)
} catch {
    $NotificationRateLimitSeconds = 180
}

function Get-ProjectNameForNotification {
    if ($ProjectName) {
        return $ProjectName
    }

    $gitRoot = $null
    try {
        $gitCmd = Get-Command git -ErrorAction SilentlyContinue
        if ($gitCmd) {
            $gitRoot = & git rev-parse --show-toplevel 2>$null
            if ($LASTEXITCODE -ne 0) {
                $gitRoot = $null
            }
        }
    } catch {
        $gitRoot = $null
    }

    if ($gitRoot) {
        return Split-Path $gitRoot -Leaf
    }

    return Split-Path (Get-Location) -Leaf
}

function Get-NotificationSubtype {
    if ($ToolName -eq 'codex' -and $HookData -match 'codex-input-question') {
        $thread = Get-JsonStringValue -Json $HookData -Key 'thread-id'
        $turn = Get-JsonStringValue -Json $HookData -Key 'turn-id'
        if ($thread -and $turn) { return "question_${thread}_${turn}" }
        return 'question'
    }
    if ($HookData -match 'idle_prompt') {
        return "idle_prompt"
    }

    if ($HookData -match 'permission_prompt|request_permissions|sandbox_approval') {
        return "permission_prompt"
    }

    if ($HookData -match 'auth_success') {
        return "auth_success"
    }

    if ($HookData -match 'elicitation_dialog|mcp_elicitations') {
        return "elicitation_dialog"
    }

    return "notification"
}

function Get-RateLimitPath {
    param([string]$Key)

    $safeKey = ($Key -replace '[^A-Za-z0-9._-]', '_')
    return Join-Path $NotificationStateDir $safeKey
}

function Get-LegacyRateLimitPath {
    param([string]$Key)

    $safeKey = ($Key -replace '[^A-Za-z0-9._-]', '_')
    return Join-Path "$ClaudeHome\notifications" $safeKey
}

function Test-RateLimited {
    param(
        [string]$Key,
        [int]$WindowSeconds
    )

    if ($WindowSeconds -le 0) {
        return $false
    }

    $path = Get-RateLimitPath $Key
    if (-not (Test-Path $path)) {
        $legacyPath = Get-LegacyRateLimitPath $Key
        if (Test-Path $legacyPath) {
            $path = $legacyPath
        }
    }

    if (-not (Test-Path $path)) {
        return $false
    }

    try {
        $lastTime = [long]((Get-Content $path -Raw -ErrorAction Stop).Trim())
    } catch {
        return $false
    }

    $currentTime = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    return (($currentTime - $lastTime) -lt $WindowSeconds)
}

function Update-RateLimit {
    param([string]$Key)

    if (-not (Test-Path $NotificationStateDir)) {
        New-Item -ItemType Directory -Path $NotificationStateDir -Force | Out-Null
    }

    $currentTime = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    $path = Get-RateLimitPath $Key
    $currentTime | Set-Content $path -Encoding ASCII

    $legacyPath = Get-LegacyRateLimitPath $Key
    if ($legacyPath -ne $path -and (Test-Path $legacyPath)) {
        Remove-Item $legacyPath -Force -ErrorAction SilentlyContinue
    }
}

# CODE-NOTIFY CODEX DEDUPE V2
# Use a separate 4-second dedupe key for each Codex thread + turn.
# This leaves the cooldown for Claude and other tools unchanged.
$StopRateLimitKey = "last_stop_notification"
if ($ToolName -eq "codex" -and $HookType -eq "stop") {
    $StopRateLimitSeconds = 4
    $codexThread = Get-JsonStringValue -Json $HookData -Key "thread-id"
    $codexTurn = Get-JsonStringValue -Json $HookData -Key "turn-id"

    if ($codexThread -and $codexTurn) {
        $StopRateLimitKey = "last_stop_codex_${codexThread}_${codexTurn}"
    } elseif ($codexThread) {
        $StopRateLimitKey = "last_stop_codex_${codexThread}"
    } else {
        # No IDs available: isolate the fallback cooldown by project.
        $StopRateLimitKey = "last_stop_codex_$ProjectName"
    }

    # If Codex reports a generic 'workdir' path, try the original
    # workspace recorded in that Codex thread's local rollout metadata.
    # If no reliable metadata is available, leave the name unchanged.
    if ($ProjectName -eq "workdir" -and $codexThread -match '^[0-9a-fA-F-]{32,36}$') {
        try {
            $codexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE '.codex' }
            $sessionFolder = Join-Path $codexHome 'sessions'
            if (Test-Path -LiteralPath $sessionFolder -PathType Container) {
                $rollouts = @(Get-ChildItem -LiteralPath $sessionFolder -Recurse -File -Filter "rollout-*$codexThread*.jsonl" -ErrorAction SilentlyContinue | Select-Object -First 3)
                foreach ($rollout in $rollouts) {
                    $firstLine = Get-Content -LiteralPath $rollout.FullName -TotalCount 1 -ErrorAction Stop
                    $metadata = $firstLine | ConvertFrom-Json -ErrorAction Stop
                    if ($metadata.type -ne 'session_meta' -or -not $metadata.payload.cwd) { continue }
                    $rawCwd = [string]$metadata.payload.cwd
                    $candidate = Split-Path -Path ($rawCwd.TrimEnd('\', '/')) -Leaf
                    if ($candidate -and $candidate -ne 'workdir') {
                        $ProjectName = $candidate
                        break
                    }
                }
            }
        } catch {
            # Project metadata may be missing or unavailable; notifications still work.
        }
    }
}
# Claude Code events arrive with a session ID (and usually no per-turn ID).
# Use a per-session key, rather than suppressing another project globally.
if ($ToolName -eq 'claude' -and $HookType -eq 'stop') {
    $claudeSession = Get-JsonStringValue -Json $HookData -Key 'session_id'
    $claudeTurn = Get-JsonStringValue -Json $HookData -Key 'claude_turn_id'
    if ($claudeSession -match '^[A-Za-z0-9_-]{6,100}$' -and $claudeTurn -match '^[A-Za-z0-9_-]{6,100}$') {
        $StopRateLimitKey = "last_stop_claude_${claudeSession}_${claudeTurn}"
    } elseif ($claudeSession -match '^[A-Za-z0-9_-]{6,100}$') {
        $StopRateLimitKey = "last_stop_claude_${claudeSession}"
    } else {
        $StopRateLimitKey = "last_stop_claude_$ProjectName"
    }
    $StopRateLimitSeconds = 4
}
# Function to check if notification should be suppressed
function Test-ShouldSuppressNotification {
    # Skip suppression checks for test notifications
    if ($HookType -eq "test") {
        return $false
    }

    if ($HookType -eq "stop" -and (Test-RateLimited -Key $StopRateLimitKey -WindowSeconds $StopRateLimitSeconds)) {
        return $true
    }

    if ($HookType -eq "notification") {
        $notificationKey = "last_notification_{0}_{1}_{2}" -f $ToolName, (Get-ProjectNameForNotification), (Get-NotificationSubtype)
        $window = $NotificationRateLimitSeconds
        if (($ToolName -eq 'codex' -and $HookData -match 'codex-input-question') -or ($ToolName -eq 'claude' -and $HookData -match 'possible_question')) { $window = 4 }
        if (Test-RateLimited -Key $notificationKey -WindowSeconds $window) {
            return $true
        }
    }

    # For Stop hooks: Check if stop_hook_active is true
    # This means Claude is still working (continuing from a previous stop hook)
    # We should only notify when Claude has truly finished
    if ($HookType -eq "stop" -and $HookData) {
        if ($HookData -match '"stop_hook_active"\s*:\s*true') {
            return $true  # Suppress - Claude is still working
        }
    }

    # Check for auto-accept environment variable (Issue #7)
    if ($env:CLAUDE_AUTO_ACCEPT -eq "true") {
        return $true
    }

    # Check if hook data indicates auto-acceptance
    if ($HookData -and $HookData -match '"autoAccepted"\s*:\s*true') {
        return $true
    }

    return $false
}

# Check if notification should be suppressed
if ($HookType -eq "stop" -or $HookType -eq "notification") {
    if (Test-ShouldSuppressNotification) {
        exit 0  # Skip this notification
    }
}

if ($HookType -eq "stop") {
    Update-RateLimit -Key $StopRateLimitKey
} elseif ($HookType -eq "notification") {
    Update-RateLimit -Key ("last_notification_{0}_{1}_{2}" -f $ToolName, (Get-ProjectNameForNotification), (Get-NotificationSubtype))
}

if (-not $ProjectName) {
    $ProjectName = Get-ProjectNameForNotification
}

# Set notification content based on hook type
switch ($HookType.ToLower()) {
    "stop" {
        $Title = "$ToolDisplay - Task Complete"
        $Message = "$ToolDisplay completed the task in $ProjectName"
    }
    "notification" {
        $Title = "$ToolDisplay - Input Required"
        $Message = "$ToolDisplay needs your input in $ProjectName"
    }
    "pretooluse" {
        $Title = "$ToolDisplay - Command Approval"
        $Message = "$ToolDisplay wants to run a command in $ProjectName"
    }
    "error" {
        $Title = "$ToolDisplay - Error"
        $Message = "An error occurred in $ProjectName"
    }
    "test" {
        $Title = "Code-Notify Test"
        $Message = "Notifications are working correctly!"
    }
    "usage" {
        $Title = if ($env:CODE_NOTIFY_USAGE_TITLE) { $env:CODE_NOTIFY_USAGE_TITLE } else { "$ToolDisplay usage alert" }
        $Message = if ($env:CODE_NOTIFY_USAGE_MESSAGE) { $env:CODE_NOTIFY_USAGE_MESSAGE } else { "$ToolDisplay usage changed" }
    }
    "usage_reset" {
        $Title = if ($env:CODE_NOTIFY_USAGE_TITLE) { $env:CODE_NOTIFY_USAGE_TITLE } else { "$ToolDisplay token limit reset" }
        $Message = if ($env:CODE_NOTIFY_USAGE_MESSAGE) { $env:CODE_NOTIFY_USAGE_MESSAGE } else { "$ToolDisplay tokens have reset. Usage is back to 100%." }
    }
    default {
        $Title = $ToolDisplay
        $Message = "Status update: $HookType"
    }
}

function Send-ChannelDeliveryLocal {
    if (-not (Test-Path $ChannelsFile)) {
        return
    }

    try {
        $config = Get-Content $ChannelsFile -Raw | ConvertFrom-Json
    } catch {
        return
    }

    if (-not $config.enabled) {
        return
    }

    foreach ($channel in @($config.channels)) {
        try {
            $text = $Title
            if ($Message) { $text = "$text`n$Message" }
            if ($ProjectName) { $text = "$text`nProject: $ProjectName" }
            # CODE-NOTIFY COMPACT AGENT CHANNEL MESSAGE V0.6
            # Format the same metrics for Codex and Claude Code.
            # The optional final-reply embed remains disabled below.
            if ($ToolName -in @('codex', 'claude') -and ($HookType -eq 'stop' -or $HookType -eq 'notification')) {
                # Structured telemetry arrives from the corresponding agent adapter.
                $agentData = $null
                try { $agentData = $HookData | ConvertFrom-Json -ErrorAction Stop } catch { }
                $agentInfo = if ($ToolName -eq 'codex') { $agentData.codex_notify } else { $agentData.claude_notify }
                $sessionTitle = ''
                $sessionId = if ($ToolName -eq 'codex') { [string]$agentData.'thread-id' } else { [string]$agentData.session_id }
                $sessionTranscript = if ($ToolName -eq 'claude') { [string]$agentData.transcript_path } else { '' }
                $resolver = Join-Path $CodeNotifyConfigDir 'session_title.py'
                $python = Get-Item "$env:LOCALAPPDATA\Programs\Python\Python3*\python.exe", "$env:ProgramFiles\Python3*\python.exe" -ErrorAction SilentlyContinue |
                    Sort-Object { $_.VersionInfo.FileVersionRaw } | Select-Object -Last 1 -ExpandProperty FullName

                if ($sessionId -and (Test-Path $resolver) -and $python) {
                    try {
                        [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
                        $sessionTitle = (& $python $resolver $ToolName $sessionId $sessionTranscript 2>$null | Select-Object -First 1)
                    } catch { }
                }
                $kind = [string]$agentInfo.kind
                $now = [DateTimeOffset]::Now.ToString('yyyy-MM-dd HH:mm:ss zzz')
                $text = "⋄ ──────────────────────────"
                if ($kind -eq 'possible_question') {
                    $text += "`n**$ToolDisplay may need your reply**`n**Project:** ``$ProjectName```n**Time:** ``$now``"
                } elseif ($HookType -eq 'notification') {
                    $text += "`n**$ToolDisplay needs your input**`n**Project:** ``$ProjectName```n**Time:** ``$now``"
                } elseif ($HookType -eq 'stop') {
                    $text += "`n**$ToolDisplay task completed**`n**Project:** ``$ProjectName```n**Time:** ``$now``"
                }
                $stats = $agentInfo.metrics
                $details = @()
                if ($null -ne $stats) {
                    if ($null -ne $stats.duration_seconds) {
                        $seconds = [int]$stats.duration_seconds
                        if ($seconds -ge 0) {
                            $minutes = [math]::Floor($seconds / 60)
                            $remainder = $seconds % 60
                            $prefix = if ($stats.duration_approximate) { '~' } else { '' }
                            $details += ("`n" + ('**Duration:** `{0}{1}m {2:D2}s`' -f $prefix, $minutes, [int]$remainder))
                        }
                    }
                    if ($stats.model) {
                        $details += ('**Model:** `{0}`' -f [string]$stats.model)
                    }
                    if ($stats.reasoning_effort) { $details += ('**Effort:** `{0}`' -f [string]$stats.reasoning_effort) }
                    if ($stats.mode) { $details += ('**Mode:** `{0}`' -f [string]$stats.mode) }
                    
                    $t = $stats.turn_tokens
                    if ($null -ne $t) {
                        if ($null -ne $t.input_tokens -and $null -ne $t.output_tokens) {
                            $details += ("`n" + ('**This turn:** `{0:N0}` in / `{1:N0}` out' -f [long]$t.input_tokens, [long]$t.output_tokens))
                        } elseif ($null -ne $t.total_tokens) {
                            $details += ("`n" + ('**This turn:** `{0:N0}` tokens' -f [long]$t.total_tokens))
                        }
                    }
                    if ($null -ne $stats.context_percent_approx) {
                        $details += ('**Context (approx.):** `{0:N1}% used`' -f [double]$stats.context_percent_approx)
                    }
                    $limits = $stats.rate_limit_used_percent
                    $windows = $stats.rate_limit_window_minutes
                    $resets = $stats.rate_limit_resets_at
                    foreach ($field in @('primary', 'secondary')) {
                        if ($null -eq $limits -or $null -eq $limits.$field) { continue }
                        $windowMins = if ($null -ne $windows) { $windows.$field } else { $null }
                        $label = if ($null -ne $windowMins -and [int]$windowMins -eq 300) { '5-hour limit' } elseif ($null -ne $windowMins -and [int]$windowMins -eq 10080) { 'Weekly limit' } else { "$field limit" }
                        $details += ("`n" + ('**{0}:** `{1:N1}% left`' -f $label, (100.0 - [double]$limits.$field)))
                        # Display the server-reported absolute reset instant in the
                        # machine's local timezone; countdown is as of send time.
                        # Do not guess a reset if Codex omitted resets_at.
                        $resetEpoch = if ($null -ne $resets) { $resets.$field } else { $null }
                        if ($null -ne $resetEpoch) {
                            try {
                                $resetSeconds = [long]$resetEpoch
                                if ($resetSeconds -ge 1577836800 -and $resetSeconds -lt 4102444800) {
                                    $resetLocal = [DateTimeOffset]::FromUnixTimeSeconds($resetSeconds).ToLocalTime()
                                    $resetDateText = $resetLocal.ToString('yyyy-MM-dd h:mm:ss tt zzz', [Globalization.CultureInfo]::InvariantCulture)
                                    $nowUnix = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
                                    $secondsLeft = $resetSeconds - $nowUnix
                                    if ($secondsLeft -gt 0) {
                                        $minutesLeft = [long][math]::Ceiling($secondsLeft / 60.0)
                                        $daysLeft = [long][math]::Floor($minutesLeft / 1440)
                                        $hoursLeft = [long][math]::Floor(($minutesLeft % 1440) / 60)
                                        $minsLeft = [long]($minutesLeft % 60)
                                        $parts = @()
                                        if ($daysLeft -gt 0) { $parts += ('{0}d' -f $daysLeft) }
                                        if ($hoursLeft -gt 0) { $parts += ('{0}h' -f $hoursLeft) }
                                        if ($minsLeft -gt 0 -or $parts.Count -eq 0) { $parts += ('{0}m' -f $minsLeft) }
                                        $details += (">Resets in ``{0}`` `n>``{1}`` (local)" -f ($parts -join ' '), $resetDateText)
                                    } else {
                                        # This is an old snapshot; do not imply new quota
                                        # is already available without an updated observation.
                                        $details += ('>Last reported reset `{0}` (snapshot may be stale)' -f $resetDateText)
                                    }
                                }
                            } catch { } # Reset display is optional; keep Discord delivery working.
                        }
                    }
                    if ($stats.reply_excerpt) {
                        $details += ('**Reply excerpt:** {0}' -f [string]$stats.reply_excerpt)
                    }
                }
                if ($sessionTitle) { $text += "`n**Thread:** $sessionTitle" }
                if ($details.Count -gt 0) {
                    $text += "`n" + ($details -join "`n")
                } elseif ($HookType -eq 'stop') {
                    $text += "`nUsage details not available for this turn"
                }

            }
            $text += "`n⋄ ──────────────────────────"

            if ($channel.provider -eq "discord") {
                # Codex's final answer stays in its own Markdown-capable embed;
                # unlike a giant code block, this renders lists and fenced code.
                $message = @{ content = $text; allowed_mentions = @{ parse = @() } }
                <# 
                if ($ToolName -eq 'codex' -and ($HookType -eq 'stop' -or $HookType -eq 'notification')) {
                    $reply = [string]$codexData.codex_notify.final_reply
                    if ($reply) {
                        # Discord embed descriptions are capped at 4096 chars.
                        # The stdin adapter pre-truncates at 3750 for headroom.
                        $reply = if ($reply.Length -le 3950) { $reply } else { $reply.Substring(0, 3900) + "… (truncated)" }
                        $message.embeds = @(@{
                            title = 'Codex final response'
                            description = $reply
                        })
                    }
                }
                #>
                $payload = $message | ConvertTo-Json -Depth 12
            } else {
                $payload = @{ text = $text } | ConvertTo-Json -Depth 10
            }


            # Windows PowerShell 5.1 can mishandle non-ASCII request bodies if
            # string encoding is inferred. Send explicit UTF-8 for Markdown replies.
            $payloadBytes = [System.Text.Encoding]::UTF8.GetBytes($payload)
            Invoke-RestMethod -Uri $channel.url -Method Post -Body $payloadBytes -ContentType "application/json; charset=utf-8" -TimeoutSec 5 | Out-Null
        } catch {
            # Do not include webhook URLs or message text in diagnostic logs.
            if ($ToolName -in @('codex', 'claude')) {
                try {
                    $deliveryLog = Join-Path $CodeNotifyConfigDir 'delivery-errors.log'
                    $errorKind = $_.Exception.GetType().Name
                    Add-Content -LiteralPath $deliveryLog -Value ("{0} provider={1} error={2}" -f (Get-Date -Format 'o'), $channel.provider, $errorKind) -ErrorAction SilentlyContinue
                } catch { }
            }
        }
    }
}

# Log notification
function Write-NotificationLog {
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logEntry = "[$timestamp] [$ToolName] [$ProjectName] $Title - $Message"

    $logDir = Split-Path $LogFile -Parent
    if (-not (Test-Path $logDir)) {
        New-Item -ItemType Directory -Path $logDir -Force | Out-Null
    }

    Add-Content -Path $LogFile -Value $logEntry -ErrorAction SilentlyContinue
}

# Execute
Send-ChannelDeliveryLocal
Write-NotificationLog

exit 0

