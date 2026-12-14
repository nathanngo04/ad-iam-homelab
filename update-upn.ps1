# Switch users in the SonderEnergy Users OU to the cloud-routable UPN suffix
$suffix = "nathanhuynh04gmail.onmicrosoft.com"
$ou     = "OU=Users,OU=SonderEnergy,DC=sonderenergy,DC=internal"

Get-ADUser -Filter * -SearchBase $ou | ForEach-Object {
    $newUPN = "$($_.SamAccountName)@$suffix"

    if ($_.UserPrincipalName -eq $newUPN) {
        Write-Host "SKIP: $($_.SamAccountName) already uses $suffix" -ForegroundColor Yellow
    }
    else {
        Set-ADUser -Identity $_ -UserPrincipalName $newUPN
        Write-Host "UPDATED: $($_.SamAccountName) -> $newUPN" -ForegroundColor Green
    }
}