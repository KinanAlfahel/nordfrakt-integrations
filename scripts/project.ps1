# project start   Starts everything in the background and tells you when it is ready
# project stop    Stops everything
param([Parameter(Position = 0)][string]$Command)

$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot
$logs = "$root\.logs"
$compose = "docker compose -f `"$root\infra\docker-compose.yml`""
$workflows = "http://localhost:7071/runtime/webhooks/workflow/api/management/workflows?api-version=2019-10-01-edge-preview"

function Test-Port($port) { [bool](Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue) }

function Test-Docker { cmd /c "docker info >nul 2>&1"; $LASTEXITCODE -eq 0 }

# Runs a command, keeps its output in a log file, and shows the log only if it fails
function Invoke-Logged($line, $log) {
    cmd /c "$line > `"$logs\$log`" 2>&1"
    if ($LASTEXITCODE) { Get-Content "$logs\$log" -Tail 15; throw "This failed: $line" }
}

function Start-Hidden($folder, $line, $log) {
    Start-Process cmd -ArgumentList "/c `"$line > `"$logs\$log`" 2>&1`"" -WorkingDirectory $folder -WindowStyle Hidden
}

function Stop-Func {
    Get-NetTCPConnection -LocalPort 7071, 7072 -State Listen -ErrorAction SilentlyContinue |
        Select-Object -ExpandProperty OwningProcess -Unique |
        ForEach-Object { Get-Process -Id $_ -ErrorAction SilentlyContinue } |
        Where-Object { $_.ProcessName -eq "func" } |
        ForEach-Object { cmd /c "taskkill /PID $($_.Id) /T /F >nul 2>&1" }
}

function Wait-For($name, $log, [scriptblock]$check) {
    $end = (Get-Date).AddMinutes(5)
    while ($true) {
        try { if (& $check) { "  OK  $name"; return } } catch { }
        if ((Get-Date) -gt $end) {
            if ($log) { Get-Content "$logs\$log" -Tail 15 }
            throw "$name did not start within 5 minutes."
        }
        Start-Sleep 3
    }
}

function Start-Project {
    New-Item $logs -ItemType Directory -Force | Out-Null
    if (-not (Test-Docker)) {
        "Starting Docker Desktop..."
        $desktop = "$env:ProgramFiles\Docker\Docker\Docker Desktop.exe"
        if (-not (Test-Path $desktop)) { throw "Docker is not running. Open Docker Desktop and try again." }
        Start-Process $desktop
        Wait-For "Docker" $null { Test-Docker }
    }

    "Starting the project. This takes a minute or two..."
    Stop-Func
    Invoke-Logged "$compose up -d" "docker.log"
    Wait-For "Containers" "docker.log" { (Test-Port 10000) -and (Test-Port 2222) -and (Test-Port 8010) -and (Test-Port 8011) }

    $func = "$env:USERPROFILE\.azurelogicapps\dependencies\FuncCoreTools\func.exe"
    if (-not (Test-Path $func)) { $func = "func" }
    Start-Hidden "$root\functions\InvoiceRules" "func start --port 7072" "invoice-rules.log"
    Start-Hidden "$root\logicapps\nordfrakt-invoices" "`"$func`" host start" "logic-app.log"
    Wait-For "Business rules" "invoice-rules.log" { Test-Port 7072 }
    Wait-For "Logic App" "logic-app.log" { Invoke-RestMethod $workflows -TimeoutSec 10 }
    Start-Sleep 30
    "The project is ready."
}

function Stop-Project {
    New-Item $logs -ItemType Directory -Force | Out-Null
    "Stopping the project..."
    Stop-Func
    if (Test-Docker) { Invoke-Logged "$compose stop" "docker.log" }
    "The project is stopped."
}

try {
    switch ($Command) {
        "start" { Start-Project }
        "stop" { Stop-Project }
        default { "Use: project start   or   project stop" }
    }
}
catch { Write-Host $_.Exception.Message -ForegroundColor Red; exit 1 }
