# Starts the whole project: Docker, the invoice-rules Function and the Logic App.
# Needs: Docker Desktop, and VS Code open with the workspace (it runs Azurite).
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot

function Test-Port($port) { [bool](Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue) }

function Stop-OldFunc($port) {
    Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue |
        ForEach-Object { Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue } |
        Where-Object { $_.ProcessName -eq "func" } |
        ForEach-Object { Stop-Process -Id $_.Id -ErrorAction SilentlyContinue; "Stopped an old run on port $port" }
}

function Start-Window($title, $folder, $command) {
    $script = "`$Host.UI.RawUI.WindowTitle = '$title'; Set-Location '$folder'; $command"
    Start-Process powershell -ArgumentList "-NoExit", "-Command", $script
}

function Wait-For($name, [scriptblock]$check) {
    $end = (Get-Date).AddMinutes(5)
    while ($true) {
        try { if (& $check) { "OK    $name"; return } } catch { }
        if ((Get-Date) -gt $end) { throw "$name did not start within 5 minutes. Look at its window for the reason." }
        Start-Sleep 3
    }
}

if (-not (Test-Port 10000)) { throw "Azurite is not running. Open the workspace in VS Code, press Ctrl+Shift+P and run 'Azurite: Start'." }

docker compose -f "$root\infra\docker-compose.yml" up -d
if ($LASTEXITCODE) { throw "Docker could not start the containers. Is Docker Desktop running?" }

Stop-OldFunc 7071
Stop-OldFunc 7072
Start-Window "invoice-rules (7072)" "$root\functions\InvoiceRules" "func start --port 7072"
Start-Window "Logic App (7071)" "$root\logicapps\nordfrakt-invoices" "& '$env:USERPROFILE\.azurelogicapps\dependencies\FuncCoreTools\func.exe' host start"

"Starting. This takes a minute or two..."
Wait-For "SFTP server" { Test-Port 2222 }
Wait-For "ERP" { Test-Port 8010 }
Wait-For "Company register" { Test-Port 8011 }
Wait-For "invoice-rules Function" { Test-Port 7072 }
Wait-For "Logic App" { Invoke-RestMethod "http://localhost:7071/runtime/webhooks/workflow/api/management/workflows?api-version=2019-10-01-edge-preview" -TimeoutSec 10 }
"Waiting one minute for the first check of the SFTP folders..."
Start-Sleep 60
"Everything is ready"
