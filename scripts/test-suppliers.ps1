# Drops one file from each supplier on the SFTP server and waits until the ERP has booked all three invoices.
# Needs: Docker containers, the invoice-rules Function (port 7072) and the Logic App (port 7071, running for at least a minute).
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot
$erp = "http://localhost:8010/invoices"
$id = Get-Date -Format "HHmmss"

function Send-File($content, $path) {
    $content | docker compose -f "$root\infra\docker-compose.yml" exec -T sftp sh -c "cat > /home/nordfrakt/inbound/$path"
    if ($LASTEXITCODE) { throw "Could not send $path" }
    "Sent $path"
}

$a = (Get-Content "$root\samples\supplier-a-invoice.xml" -Raw) -replace "A-1001", "A-$id"
$b = (Get-Content "$root\samples\supplier-b-invoices.txt" -Raw) -replace "B-2001", "B-$id-1" -replace "B-2002", "B-$id-2"
Send-File $a "supplier-a/A-$id.xml"
Send-File $b "supplier-b/B-$id.txt"

$expected = "A-$id", "B-$id-1", "B-$id-2"
"Waiting for the ERP to book: $($expected -join ', ')"
$end = (Get-Date).AddMinutes(3)
do {
    Start-Sleep 5
    $booked = @((Invoke-RestMethod $erp) | ForEach-Object { $_ } | Where-Object { $expected -contains $_.invoiceNumber })
} while ($booked.Count -lt 3 -and (Get-Date) -lt $end)

$booked | ForEach-Object { "OK    $($_.invoiceNumber)  $($_.supplierId)  $($_.totalToPay) $($_.currency)  booking $($_.bookingId)" }
$missing = $expected | Where-Object { @($booked | ForEach-Object { $_.invoiceNumber }) -notcontains $_ }
if ($missing) { throw "Not booked within 3 minutes: $($missing -join ', ')" }
"All 3 invoices are booked"
