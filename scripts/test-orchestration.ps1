# Sends six invoices to the main orchestration and checks every answer.
# Needs: Docker containers, the invoice-rules Function (port 7072) and the Logic App (port 7071).
$ErrorActionPreference = "Stop"
$api = "http://localhost:7071/runtime/webhooks/workflow/api/management/workflows/process-invoice"
$erp = "http://localhost:8010"
$v = "api-version=2019-10-01-edge-preview"

$url = (Invoke-RestMethod -Method Post "$api/triggers/When_an_invoice_is_received/listCallbackUrl?$v").value
$sample = Get-Content "$PSScriptRoot\..\samples\standard-invoice.xml" -Raw
$number = "TEST-" + (Get-Date -Format "HHmmss")
$good = $sample -replace "A-1001", $number
$script:mistakes = 0

function Test-Invoice($name, $invoice, $expected) {
    $answer = Invoke-RestMethod -Method Post $url -Body $invoice -ContentType "application/xml" -TimeoutSec 240
    if ($answer.status -eq $expected) { $mark = "OK   " } else { $mark = "WRONG"; $script:mistakes++ }
    "$mark $name -> $($answer.status) $($answer.reason)"
    $answer.errors | Where-Object { $_ } | ForEach-Object { "        - $($_.message)" }
}

Test-Invoice "Good invoice" $good "booked"
Test-Invoice "Same invoice again" $good "already-booked"
Test-Invoice "Two mistakes" ($good -replace "550199-0013", "550199-0014" -replace "2027-02-03", "2027-01-03") "rejected"
Test-Invoice "Company not active" ($good -replace "550199-0013", "550197-0015") "rejected"
Test-Invoice "Unknown company" ($good -replace "550199-0013", "550196-0016") "rejected"

"      The ERP is now down. The Logic App tries 5 times, so this takes a minute or two..."
Invoke-RestMethod -Method Put "$erp/simulation" -Body '{"down": true}' -ContentType "application/json" | Out-Null
try { Test-Invoice "ERP down" ($good -replace $number, "$number-B") "failed" }
finally { Invoke-RestMethod -Method Put "$erp/simulation" -Body '{"down": false}' -ContentType "application/json" | Out-Null }

if ($script:mistakes) { throw "$($script:mistakes) of 6 answers were wrong" }
"All 6 answers are right"
