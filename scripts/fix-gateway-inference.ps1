<#
.SYNOPSIS
  Restores inference for the GJS-LAPTOP OpenClaw gateway (2026-11-30).
  Cause: on 2026-11-06 the Mac Studio's LM Studio went loopback-only with token auth, so the laptop's
  primary (lmstudio @ <MAC_TAILNET_IP>:1234) has been unreachable since. Fix: route the laptop to the Mac's
  Ollama, which Tailscale Serve publishes tailnet-only on :11434, and repair the laptop Ollama fallback.

.DESCRIPTION
  1. Probe (read-only): laptop Ollama service/models/tiny generate; Mac Ollama tags/tiny generate over the tailnet.
  2. If the laptop Ollama service is inactive, start it (root) and re-test.
  3. If the Mac Ollama answers with -PrimaryModel: back up openclaw.json, add provider "ollama-mac"
     (cloned from "ollama-local", host swapped), allow its models, set the default primary to it, keep the
     Granite fallback/utility, validate. Restores the backup if validation fails.
  -ProbeOnly stops after step 1. Transcript: .local/gateway-updates/inference-fix-<stamp>.log
#>
[CmdletBinding()]
param([string]$Distro = 'OpenClawGateway', [string]$User = 'openclaw', [string]$Mac = $env:OKH_MAC_TAILNET_IP,
      [string]$PrimaryModel = 'gpt-oss:20b', [string]$AltModel = 'mistral-small3.1:24b', [switch]$ProbeOnly)
$ErrorActionPreference = 'Stop'
if (-not $Mac) { throw 'Pass -Mac, or set the OKH_MAC_TAILNET_IP user environment variable to the Mac Studio Tailscale address.' }
$repo = Split-Path -Parent $PSScriptRoot
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
Start-Transcript -Path (Join-Path $repo ".local\gateway-updates\inference-fix-$stamp.log") | Out-Null
function Invoke-Gateway([string]$Command, [string]$As = $User, [switch]$AllowFail) {
  Write-Host "`n>>> [$As] $(($Command -split "`n")[0])" -ForegroundColor Cyan
  (($Command -replace "`r", '') + "`n#") | wsl.exe -d $Distro -u $As -- bash -l -s | Out-Host
  $code = $LASTEXITCODE
  if ($code -ne 0) { if ($AllowFail) { Write-Host "(exit $code)" -ForegroundColor Yellow; return $false } else { throw "Step failed with exit code ${code}" } }
  return $true
}
$gen = { param($h, $m) "curl -s -m 180 http://${h}:11434/api/generate -d '{""model"":""$m"",""prompt"":""Reply with the single word pong."",""stream"":false,""options"":{""num_predict"":300}}' | python3 -c 'import sys,json; d=json.load(sys.stdin); print(""response="", repr(d.get(""response"",""""))[:60], ""thinking_chars="", len(d.get(""thinking"","""") or """"), ""error="", d.get(""error"")); sys.exit(0 if (d.get(""response"") or d.get(""thinking"")) else 1)'" }
try {
  Write-Host "== 1. Probe ==" -ForegroundColor Green
  Invoke-Gateway "systemctl is-active ollama; systemctl is-enabled ollama 2>&1; curl -s -m 8 http://127.0.0.1:11434/api/version; echo; curl -s -m 8 http://127.0.0.1:11434/api/tags | python3 -c 'import sys,json; print([m[""name""] for m in json.load(sys.stdin)[""models""]])'; nvidia-smi --query-gpu=name,memory.used,memory.total --format=csv,noheader 2>&1 | head -2" -AllowFail | Out-Null
  $laptopOk = Invoke-Gateway (& $gen '127.0.0.1' 'granite4.1:3b') -AllowFail
  Invoke-Gateway "curl -s -m 10 -o /dev/null -w 'mac lmstudio :1234 http=%{http_code}\n' http://${Mac}:1234/v1/models; curl -s -m 10 http://${Mac}:11434/api/tags | python3 -c 'import sys,json; print(""mac ollama models:"", [m[""name""] for m in json.load(sys.stdin)[""models""]])'" -AllowFail | Out-Null
  $macOk = Invoke-Gateway (& $gen $Mac $PrimaryModel) -AllowFail
  Write-Host "`nlaptop granite: $laptopOk   mac $PrimaryModel : $macOk" -ForegroundColor Yellow
  if ($ProbeOnly) { return }

  if (-not $laptopOk) {
    Write-Host "`n== 2. Laptop Ollama repair ==" -ForegroundColor Green
    Invoke-Gateway "systemctl is-active ollama || { systemctl enable --now ollama 2>&1 | tail -3; sleep 8; }; systemctl is-active ollama; journalctl -u ollama --no-pager -n 15 | cut -c1-200" -As root -AllowFail | Out-Null
    $laptopOk = Invoke-Gateway (& $gen '127.0.0.1' 'granite4.1:3b') -AllowFail
    Write-Host "laptop granite after repair: $laptopOk" -ForegroundColor Yellow
  }

  if (-not $macOk) { throw "Mac Ollama did not answer with $PrimaryModel over the tailnet; config left unchanged." }

  Write-Host "`n== 3. Route primary to Mac Ollama ==" -ForegroundColor Green
  $cfg = @"
set -e
cp ~/.openclaw/openclaw.json ~/openclaw-backups/openclaw.json.pre-inference-$stamp
python3 - <<'PY'
import json, copy
p='/home/openclaw/.openclaw/openclaw.json'; c=json.load(open(p))
prov=c['models']['providers']
src=copy.deepcopy(prov['ollama-local'])
src['baseUrl']=src['baseUrl'].replace('127.0.0.1','$Mac').replace('localhost','$Mac')
tmpl=dict(prov['ollama-local']['models'][0]); tmpl.pop('maxTokens', None)
def m(i,n,ctx): d=dict(tmpl); d.update(id=i, name=n, contextWindow=ctx); return d
src['models']=[m('$PrimaryModel','gpt-oss 20B (Mac Studio, Ollama)',32768), m('$AltModel','Mistral Small 3.1 24B (Mac Studio, Ollama)',32768)]
prov['ollama-mac']=src
d=c['agents']['defaults']
d.setdefault('models',{})['ollama-mac/$PrimaryModel']={}
d['models']['ollama-mac/$AltModel']={}
d['model']['primary']='ollama-mac/$PrimaryModel'
fb=d['model'].get('fallbacks',[])
if 'ollama-local/granite4.1:3b' not in fb: fb.append('ollama-local/granite4.1:3b')
d['model']['fallbacks']=fb
json.dump(c, open(p,'w'), indent=2)
print('baseUrl', src['baseUrl']); print('primary', d['model']['primary'], 'fallbacks', fb)
PY
"@
  Invoke-Gateway $cfg | Out-Null
  if (-not (Invoke-Gateway "if openclaw config validate --help >/dev/null 2>&1; then openclaw config validate 2>&1 | tail -8; test `${PIPESTATUS[0]} -eq 0; else python3 -c 'import json; json.load(open(""/home/openclaw/.openclaw/openclaw.json""))' && echo 'json ok (config validate unavailable)'; fi" -AllowFail)) {
    Invoke-Gateway "cp ~/openclaw-backups/openclaw.json.pre-inference-$stamp ~/.openclaw/openclaw.json && echo RESTORED" | Out-Null
    throw 'Config validation failed; restored the previous openclaw.json.'
  }
  Invoke-Gateway "sleep 5; openclaw config get agents.defaults.model 2>&1 | tail -8; openclaw gateway status --deep 2>&1 | grep -E 'Connectivity|Listening'" -AllowFail | Out-Null
  Write-Host "`nDone. Primary: ollama-mac/$PrimaryModel. Rollback: cp ~/openclaw-backups/openclaw.json.pre-inference-$stamp ~/.openclaw/openclaw.json" -ForegroundColor Green
}
finally { Stop-Transcript | Out-Null }
