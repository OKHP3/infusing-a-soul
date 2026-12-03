<#
.SYNOPSIS
  Read-only diagnosis of "Automation heartbeat-main did not start: Session event was not admitted" (2026-12-01).
  Output: .local/gateway-updates/heartbeat-<stamp>.log. Redacts key/token-like values.
#>
[CmdletBinding()]
param([string]$Distro = 'OpenClawGateway', [string]$User = 'openclaw', [string]$JobId = '1a1a4e52-95c7-4c79-ae7c-f8e88ad4f44e')
$repo = Split-Path -Parent $PSScriptRoot
$out = Join-Path $repo ('.local\gateway-updates\heartbeat-{0}.log' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
$probe = @"
set +e
sec(){ printf '\n===== %s =====\n' "`$1"; }
red(){ sed -E 's/((key|token|secret|password|authorization)[^:=]*[:=][[:space:]]*)("?)[^",[:space:]]+/\1\3<redacted>/Ig'; }
sec "automation detail"; openclaw automations show $JobId --json 2>&1 | grep -v 'SECURITY WARNING' | red | head -90
sec "automation run history"; (openclaw automations runs $JobId --limit 15 2>&1 || openclaw automations history $JobId 2>&1) | grep -v 'SECURITY WARNING' | red | head -60
sec "automations --help (subcommands)"; openclaw automations --help 2>&1 | sed -n '/Commands:/,/^$/p' | head -40
sec "sessions list"; openclaw sessions list 2>&1 | grep -v 'SECURITY WARNING' | red | head -30
sec "main session model override"; openclaw sessions show agent:main:main --json 2>&1 | grep -iE '"(model|modelOverride|provider|status|state|archived|maintenance)"' | head -20
sec "gateway log: admission / heartbeat (last 40)"; grep -hiE 'not admitted|admission|heartbeat-main|1a1a4e52' ~/.openclaw/logs/openclaw-`$(date +%F).log ~/.openclaw/logs/openclaw-`$(date -d yesterday +%F).log /tmp/openclaw/openclaw-`$(date +%F).log 2>/dev/null | tail -40 | awk '{print substr(`$0,1,500)}' | red
sec "journal: admission (last 20)"; journalctl --user -u openclaw-gateway.service --since "-24 hours" --no-pager -o cat 2>/dev/null | grep -iE 'not admitted|admission|heartbeat' | tail -20 | cut -c1-400 | red
"@
"Heartbeat check $(Get-Date -Format o)" | Out-File -Encoding utf8 $out
((($probe -replace "`r", '') + "`n#") | wsl.exe -d $Distro -u $User -- bash -l -s 2>&1) | Out-File -Append -Encoding utf8 $out
Write-Host "Heartbeat check written to $out" -ForegroundColor Green
