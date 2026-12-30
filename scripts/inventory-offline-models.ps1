<#
.SYNOPSIS
  Read-only inventory of every model OpenClaw on GJS-LAPTOP can use, classified by whether it would still
  work fully offline (no internet, no tailnet, Mac Studio unreachable). Changes nothing; redacts secrets.
  Output: .local/gateway-updates/offline-inventory-<stamp>.log
#>
[CmdletBinding()]
param([string]$Distro = 'OpenClawGateway', [string]$User = 'openclaw', [string]$Mac = $env:OKH_MAC_TAILNET_IP)
if (-not $Mac) { throw 'Pass -Mac, or set the OKH_MAC_TAILNET_IP user environment variable to the Mac Studio Tailscale address.' }
$repo = Split-Path -Parent $PSScriptRoot
$out = Join-Path $repo ('.local\gateway-updates\offline-inventory-{0}.log' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
function W($t) { ($t | Out-String).TrimEnd() | Out-File -Append -Encoding utf8 $out }
function Sec($t) { W "`n===== $t =====" }
"Offline model inventory $(Get-Date -Format o) on $env:COMPUTERNAME" | Out-File -Encoding utf8 $out

Sec 'Windows: hardware'
$os = Get-CimInstance Win32_OperatingSystem
W ("RAM total {0:N1} GB, free {1:N1} GB" -f ($os.TotalVisibleMemorySize/1MB), ($os.FreePhysicalMemory/1MB))
W (Get-CimInstance Win32_Processor | Select-Object -First 1 Name, NumberOfCores, NumberOfLogicalProcessors | Format-List | Out-String)
$smi = Get-Command nvidia-smi -ErrorAction SilentlyContinue
if ($smi) { W (& nvidia-smi --query-gpu=name,driver_version,memory.total,memory.used --format=csv 2>&1) ; W ((& nvidia-smi 2>&1 | Select-String 'CUDA Version') -join "`n") } else { W 'nvidia-smi not on PATH' }
W (Get-PSDrive C | ForEach-Object { "C: free {0:N0} GB" -f ($_.Free/1GB) })

Sec 'Windows: local inference runtimes'
foreach ($c in 'ollama','lms','llama-server','jan') { $g = Get-Command $c -ErrorAction SilentlyContinue; W ("{0,-13} {1}" -f $c, ($(if ($g) { $g.Source } else { 'not on PATH' }))) }
W (Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match 'ollama|lm ?studio|llama|lmstudio|jan|gpt4all|koboldcpp' } | Select-Object ProcessName, Id, @{n='MB';e={[int]($_.WorkingSet64/1MB)}} | Format-Table -AutoSize | Out-String)
foreach ($p in 11434, 1234, 18803, 8080, 5001) {
  $l = Get-NetTCPConnection -State Listen -LocalPort $p -ErrorAction SilentlyContinue | Select-Object -First 1
  W ("port {0,-6} {1}" -f $p, $(if ($l) { "LISTEN by " + (Get-Process -Id $l.OwningProcess -ErrorAction SilentlyContinue).ProcessName } else { '-' }))
}
if (Get-Command ollama -ErrorAction SilentlyContinue) { W '-- Windows ollama list'; W (& ollama list 2>&1) }
if (Get-Command lms -ErrorAction SilentlyContinue) { W '-- LM Studio lms ls'; W (& lms ls 2>&1 | Select-Object -First 40) }

Sec 'Windows: model files on disk (GGUF / MLX / safetensors, >200 MB)'
$roots = @("$env:USERPROFILE\.ollama", "$env:USERPROFILE\.lmstudio", "$env:USERPROFILE\.cache\lm-studio", "$env:USERPROFILE\.cache\huggingface",
  "$env:LOCALAPPDATA\OpenClawTray", "$env:LOCALAPPDATA\OpenClaw", "$env:APPDATA\OpenClaw", "$env:LOCALAPPDATA\Packages", "$env:USERPROFILE\models",
  "$env:USERPROFILE\OKH-Local", "$env:LOCALAPPDATA\Programs") | Where-Object { Test-Path $_ }
foreach ($r in $roots) {
  Get-ChildItem -Path $r -Recurse -File -ErrorAction SilentlyContinue -Include *.gguf, *.safetensors, *.bin, *.mlx |
    Where-Object { $_.Length -gt 200MB } | ForEach-Object { W ("{0,8:N1} GB  {1}" -f ($_.Length/1GB), $_.FullName) }
}
$blobs = "$env:USERPROFILE\.ollama\models\blobs"
if (Test-Path $blobs) { W ("Windows Ollama blob store: {0:N1} GB" -f ((Get-ChildItem $blobs -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum/1GB)) }

$probe = @'
set +e
sec(){ printf '\n===== %s =====\n' "$1"; }
sec "distro: OpenClaw and runtime"; openclaw --version 2>&1 | grep -v 'SECURITY WARNING' | tail -1; ~/.openclaw/tools/node/bin/node --version; free -g | head -2; nvidia-smi --query-gpu=name,memory.total,memory.used --format=csv,noheader 2>&1 | head -2
sec "distro: OpenClaw model routing and providers (secrets shown as shape only)"
python3 - <<'PY'
import json
c=json.load(open('/home/openclaw/.openclaw/openclaw.json'))
def shp(v):
    if v is None: return None
    if isinstance(v,str): return f'<plain string len {len(v)}>'
    if isinstance(v,dict): return {k:x for k,x in v.items() if k in ('source','provider','id')}
    return type(v).__name__
def loc(u):
    u=(u or '').lower()
    if any(h in u for h in ('127.0.0.1','localhost','[::1]')): return 'LOCAL (this machine)'
    if '100.' in u.split('//')[-1][:4] or '.ts.net' in u: return 'TAILNET (Mac Studio, needs Tailscale + Mac)'
    if u.startswith('http'): return 'REMOTE (network/internet)'
    return 'built-in/unknown'
d=c.get('agents',{}).get('defaults',{})
print('primary   :', d.get('model',{}).get('primary'))
print('fallbacks :', d.get('model',{}).get('fallbacks'))
print('utility   :', d.get('utilityModel'), '| utility fallbacks:', d.get('utilityModelFallbacks') or d.get('utilityModel',{}) if isinstance(d.get('utilityModel'),dict) else '')
print('allowlist :', list((d.get('models') or {}).keys()))
for a in (c.get('agents',{}).get('list') or c.get('agents',{}).get('entries') or []):
    if isinstance(a,dict): print('agent', a.get('id'), 'model:', a.get('model'))
print()
for name,p in (c.get('models',{}).get('providers') or {}).items():
    print(f"provider {name:14} {loc(p.get('baseUrl')):45} baseUrl={p.get('baseUrl')} api={p.get('api')} key={shp(p.get('apiKey'))}")
    for m in p.get('models',[]):
        print(f"    - {m.get('id'):45} ctx={m.get('contextWindow')} maxTokens={m.get('maxTokens')} reasoning={m.get('reasoning')}")
ms=c.get('memory',{}).get('search',{})
r=ms.get('remote') or {}
print('\nmemory.search:', {k:v for k,v in ms.items() if k not in ('remote',)}, '| remote.baseUrl', r.get('baseUrl'), loc(r.get('baseUrl')), '| remote.model', r.get('model'))
t=c.get('tools',{})
w=(t.get('web') or {})
print('tools.web    :', json.dumps(w)[:600])
print('channels     :', list((c.get('channels') or {}).keys()))
print('plugins on   :', [k for k,v in (c.get('plugins',{}).get('entries') or {}).items() if isinstance(v,dict) and v.get('enabled')])
PY
sec "distro: auth profiles / cloud accounts (names only)"; openclaw models auth list 2>&1 | grep -v 'SECURITY WARNING' | head -20; openclaw models list 2>&1 | grep -v 'SECURITY WARNING' | head -40
sec "distro: laptop Ollama models (size, capabilities)"; ollama --version 2>&1 | tail -1; ollama list 2>&1
for m in $(ollama list 2>/dev/null | awk 'NR>1{print $1}'); do printf '\n-- %s\n' "$m"; ollama show "$m" 2>&1 | grep -iA8 -E '^ *(Model|Capabilities)' | grep -iE 'architecture|parameters|context length|quantization|completion|tools|thinking|vision|embedding' | sed 's/^ */   /'; done
sec "distro: what is loaded now"; ollama ps 2>&1
sec "distro: reachability right now (online baseline)"
for u in http://127.0.0.1:11434/api/version http://__MAC__:11434/api/version http://__MAC__:1234/v1/models http://__MAC__:8888/ http://__MAC__:6333/; do printf '%-45s ' "$u"; curl -s -m 6 -o /dev/null -w '%{http_code}\n' "$u" || echo fail; done
sec "distro: other local engines"; command -v llama-server vllm lmstudio 2>/dev/null; ls ~/.lmstudio 2>/dev/null | head; ss -ltnp 2>/dev/null | awk 'NR==1||/:(11434|1234|18803|8080|5001) /'
'@
Sec 'Gateway distro'
((($probe.Replace('__MAC__', $Mac) -replace "`r", '') + "`n#") | wsl.exe -d $Distro -u $User -- bash -l -s 2>&1) | Out-File -Append -Encoding utf8 $out
Write-Host "Inventory written to $out" -ForegroundColor Green
