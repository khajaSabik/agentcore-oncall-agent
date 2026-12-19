# Calls the buggy orders-api N times so its log group has fresh ERROR lines.
# Run the morning of the talk and again 10 minutes before you go on stage.
param(
    [int]$Count = 25,
    [string]$Region = "us-east-1",
    [string]$Function = ""
)

if (-not $Function) {
    $Function = terraform -chdir="$PSScriptRoot/.." output -raw orders_api_function
}

$payload = [IO.Path]::GetTempFileName()
'{"order_id":"42"}' | Set-Content -NoNewline $payload
$out = [IO.Path]::GetTempFileName()

1..$Count | ForEach-Object {
    aws lambda invoke --function-name $Function --payload "fileb://$payload" --region $Region $out | Out-Null
}

Remove-Item $payload, $out -Force -Confirm:$false
Write-Host "Invoked $Function $Count times. Errors should now be in the log group."
