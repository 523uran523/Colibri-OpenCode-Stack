param([ValidateSet('Launcher', 'Engine', 'Proxy')] [string] $Component = 'Launcher')

$ErrorActionPreference = 'Stop'

$stack = Join-Path $env:USERPROFILE 'Colibri-OpenCode-Stack'
$logs = Join-Path $stack 'logs'
$python = (Get-Command py.exe).Source
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
New-Item -ItemType Directory -Force -Path $logs | Out-Null

function Test-LocalPort($port) {
    $client = [Net.Sockets.TcpClient]::new()
    try {
        $client.Connect('127.0.0.1', $port)
        return $true
    } catch [Net.Sockets.SocketException] {
        return $false
    } finally {
        $client.Dispose()
    }
}

$env:COLI_CUDA = '0'
$env:COLI_VULKAN = '1'
$env:COLI_VK_TIER_GB = '7.5'
$env:COLI_VK_TIER_RESERVE_GB = '5.5'
$env:COLI_VK_TIER_HOST_GB = '3.5'
$env:COLI_KV_PLAN = '0'

if ($Component -eq 'Engine') {
    $worker = Start-Process -FilePath $python -WorkingDirectory $env:USERPROFILE -WindowStyle Hidden `
        -ArgumentList '-3.12 -u Colibri-Runtime-2.4.0/coli serve --model Colibri-Models/qwen3-coder-q8-packed --model-id qwen3-coder-30b-a3b-colibri --ctx 49152 --cap 24 --host 127.0.0.1 --port 8000' `
        -RedirectStandardOutput (Join-Path $logs "colibri-v24-$stamp.out.log") `
        -RedirectStandardError (Join-Path $logs "colibri-v24-$stamp.err.log") -Wait -PassThru
    exit $worker.ExitCode
}
if ($Component -eq 'Proxy') {
    Start-Process -FilePath $python -WorkingDirectory $stack -WindowStyle Hidden `
        -ArgumentList '-3.12 -u tools/colibri_proxy.py --log logs/proxy-requests.jsonl' `
        -RedirectStandardOutput (Join-Path $logs "proxy-$stamp.out.log") `
        -RedirectStandardError (Join-Path $logs "proxy-$stamp.err.log") -Wait
    return
}

$identity = [Security.Principal.WindowsIdentity]::GetCurrent().Name
$principal = New-ScheduledTaskPrincipal -UserId $identity -LogonType Interactive
$settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero)
foreach ($service in @(@{ Name = 'Engine'; Port = 8000 }, @{ Name = 'Proxy'; Port = 8001 })) {
    if (Test-LocalPort $service.Port) { continue }
    $taskName = "Colibri-Q8-$($service.Name)"
    if (-not (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue)) {
        $action = New-ScheduledTaskAction -Execute 'powershell.exe' `
            -Argument "-NoProfile -WindowStyle Hidden -File `"$PSCommandPath`" -Component $($service.Name)"
        Register-ScheduledTask -TaskName $taskName -Action $action -Principal $principal -Settings $settings | Out-Null
    }
    Start-ScheduledTask -TaskName $taskName
}
$deadline = (Get-Date).AddSeconds(90)
do {
    try {
        $catalog = Invoke-RestMethod 'http://127.0.0.1:8001/v1/models' -TimeoutSec 3
        if ($catalog.data.id -contains 'qwen3-coder-30b-a3b-colibri') {
            Write-Output "Qwen Q8 ready at http://127.0.0.1:8001/v1. Logs: $logs"
            return
        }
    } catch {
        # The proxy may be listening before Colibri finishes loading the model.
    }
    Start-Sleep -Seconds 2
} while ((Get-Date) -lt $deadline)
throw "Qwen Q8 did not become ready. See $logs"
