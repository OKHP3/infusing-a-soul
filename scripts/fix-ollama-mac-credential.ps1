<#
.SYNOPSIS
  Gives the "ollama-mac" provider its own resolvable credential (2026-11-30).
  The provider was cloned from "ollama-local", whose apiKey reference does not resolve for the new
  provider ("The configured credential could not be resolved"). Ollama ignores API keys, so this stores
  Ollama's conventional non-secret placeholder ("ollama") as store entry OLLAMA_MAC_API_KEY, limited to
  the Mac's tailnet address, and points ollama-mac.apiKey at it using the same SecretRef shape as the
  working gateway.auth.token reference. Prints reference shapes only, never values. Backs up openclaw.json.
#>
[CmdletBinding()]
param([string]$Distro = 'OpenClawGateway', [string]$User = 'openclaw', [string]$Mac = $env:OKH_MAC_TAILNET_IP)
if (-not $Mac) { throw 'Pass -Mac, or set the OKH_MAC_TAILNET_IP user environment variable to the Mac Studio Tailscale address.' }
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
Start-Transcript -Path (Join-Path $repo ".local\gateway-updates\ollama-mac-cred-$stamp.log") | Out-Null
function Invoke-Gateway([string]$Command) {
  Write-Host "`n>>> $(($Command -split "`n")[0])" -ForegroundColor Cyan
  (($Command -replace "`r", '') + "`n#") | wsl.exe -d $Distro -u $User -- bash -l -s | Out-Host
  if ($LASTEXITCODE -ne 0) { throw "Step failed with exit code $LASTEXITCODE" }
}
try {
  Invoke-Gateway @'
python3 - <<'PY'
import json
c=json.load(open('/home/openclaw/.openclaw/openclaw.json'))
def shape(v):
    if isinstance(v,str): return f"plain string (len {len(v)})"
    if isinstance(v,dict): return {k:(x if k in ('source','provider','id','kind','name') else '<omitted>') for k,x in v.items()}
    return type(v).__name__
p=c['models']['providers']
for k in ('ollama-local','ollama-mac','lmstudio'):
    print(k, 'apiKey ->', shape(p.get(k,{}).get('apiKey')), '| baseUrl', p.get(k,{}).get('baseUrl'))
print('gateway.auth.token ->', shape(c['gateway']['auth'].get('token')))
PY
'@
  Invoke-Gateway @"
set -e
cp ~/.openclaw/openclaw.json ~/openclaw-backups/openclaw.json.pre-ollama-cred-$stamp
printf %s ollama | openclaw secrets store set OLLAMA_MAC_API_KEY --kind secret --value-file - --allow-host $Mac 2>&1 | grep -v 'SECURITY WARNING' | tail -2
python3 - <<'PY'
import json, copy
p='/home/openclaw/.openclaw/openclaw.json'; c=json.load(open(p))
ref=c['gateway']['auth']['token']
if not isinstance(ref,dict) or 'id' not in ref: raise SystemExit('gateway.auth.token is not a SecretRef; aborting without changes')
new=copy.deepcopy(ref); new['id']='OLLAMA_MAC_API_KEY'
c['models']['providers']['ollama-mac']['apiKey']=new
json.dump(c, open(p,'w'), indent=2)
print('ollama-mac.apiKey ->', {k:v for k,v in new.items() if k in ('source','provider','id')})
PY
openclaw config validate 2>&1 | tail -2
openclaw secrets reload 2>&1 | tail -1
openclaw secrets audit --check 2>&1 | grep -v 'SECURITY WARNING' | head -4
"@
  Write-Host "`nDone. Rollback: cp ~/openclaw-backups/openclaw.json.pre-ollama-cred-$stamp ~/.openclaw/openclaw.json" -ForegroundColor Green
}
finally { Stop-Transcript | Out-Null }
