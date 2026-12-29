# Tests everything that can go wrong with an invoice, and checks where it ends up.
# Needs: Docker containers, the invoice-rules Function (port 7072) and the Logic App (port 7071, running for at least a minute).
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot
$erp = "http://localhost:8010"
$id = Get-Date -Format "HHmmss"
$script:mistakes = 0

function Sftp($command) { docker compose -f "$root\infra\docker-compose.yml" exec -T sftp sh -c $command }
function Send-File($content, $path) { $content | docker compose -f "$root\infra\docker-compose.yml" exec -T sftp sh -c "cat > /home/nordfrakt/inbound/$path"; "      Sent $path" }
function Test-Booked($number) { @((Invoke-RestMethod "$erp/invoices") | ForEach-Object { $_ } | Where-Object { $_.invoiceNumber -eq $number }).Count -eq 1 }
function Test-File($path) { (Sftp "test -e /home/nordfrakt/$path && echo yes || echo no") -eq "yes" }
function Set-ErpDown($down) { Invoke-RestMethod -Method Put "$erp/simulation" -Body "{`"down`": $down}" -ContentType "application/json" | Out-Null }
function Wait-Until($name, $minutes, [scriptblock]$check) {
    $end = (Get-Date).AddMinutes($minutes)
    while (-not (& $check)) {
        if ((Get-Date) -gt $end) { "WRONG $name"; $script:mistakes++; return }
        Start-Sleep 5
    }
    "OK    $name"
}
function Show-Report($file) { if (Test-File "error/$file") { Sftp "cat /home/nordfrakt/error/$file" | ForEach-Object { "        | $_" } } }

$a = Get-Content "$root\samples\supplier-a-invoice.xml" -Raw
$b = Get-Content "$root\samples\supplier-b-invoices.txt" -Raw

"1. An invoice that breaks the rules, a file that is not valid, and a file with one bad invoice"
Send-File ($a -replace "A-1001", "A-$id-1" -replace "5501990013", "5501990014") "supplier-a/A-$id-1.xml"
Send-File ($a -replace "A-1001", "A-$id-2" -replace "<Issued>.*</Issued>", "<Issued>04/01/2027</Issued>") "supplier-a/A-$id-2.xml"
Send-File ($b -replace "B-2001;2027-01-05", "B-$id-1;05/01/2027" -replace "B-2002", "B-$id-2") "supplier-b/B-$id.txt"
Wait-Until "Broken rules: report in /error" 3 { Test-File "error/supplier-a_A-$id-1.txt" }
Show-Report "supplier-a_A-$id-1.txt"
Wait-Until "Not valid: report in /error" 1 { Test-File "error/supplier-a_A-$id-2.xml.txt" }
Show-Report "supplier-a_A-$id-2.xml.txt"
Wait-Until "Bad invoice from supplier B: report in /error" 1 { Test-File "error/supplier-b_B-$id-1.txt" }
Show-Report "supplier-b_B-$id-1.txt"
Wait-Until "Good invoice in the same file: booked" 1 { Test-Booked "B-$id-2" }

"2. The ERP is down. This takes a few minutes, because the Logic App tries several times"
Set-ErpDown "true"
try {
    Send-File ($a -replace "A-1001", "A-$id-3") "supplier-a/A-$id-3.xml"
    Wait-Until "ERP down: invoice saved in /retry" 5 { Test-File "retry/supplier-a_A-$id-3.xml" }
} finally { Set-ErpDown "false" }
"      The ERP is up again. Now we wait for the retry workflow"
Wait-Until "Retry: booked without anyone doing anything" 5 { Test-Booked "A-$id-3" }
Wait-Until "Retry: /retry is empty again" 1 { -not (Test-File "retry/supplier-a_A-$id-3.xml") }

"3. The original files"
Wait-Until "Nothing left in /inbound" 1 { -not (Sftp "find /home/nordfrakt/inbound -type f -name '*$id*'") }
Wait-Until "All 4 originals are in /archive" 1 { @(Sftp "find /home/nordfrakt/archive -type f -name '*$id*'").Count -eq 4 }

if ($script:mistakes) { throw "$($script:mistakes) checks went wrong" }
"All 9 checks are right"
