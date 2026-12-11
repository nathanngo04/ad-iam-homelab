# bulk-onboard.ps1
# Creates new hires for Sonder Energy Services from a CSV file

# --- Section 1: Read the new-hire list ---
$hires = Import-Csv -Path "C:\Scripts\new-hires.csv"
$hires | Format-Table

# --- Section 2: Check each hire, then create the ones that pass ---
$tempPassword = Read-Host "Temporary password for new hires" -AsSecureString

foreach ($hire in $hires) {
    $sam = "$($hire.FirstName).$($hire.LastName)".ToLower()
    $exists  = Get-ADUser -Filter "SamAccountName -eq '$sam'"
    $manager = Get-ADUser -Filter "SamAccountName -eq '$($hire.Manager)'"

    if ($exists) {
        Write-Host "SKIP:    $sam already exists" -ForegroundColor Yellow
    }
    elseif (-not $manager) {
        Write-Host "ERROR:   manager '$($hire.Manager)' not found for $sam" -ForegroundColor Red
    }
    else {
        $ou = "OU=$($hire.Department),OU=Users,OU=SonderEnergy,DC=sonderenergy,DC=internal"

        New-ADUser -Name "$($hire.FirstName) $($hire.LastName)" `
            -GivenName $hire.FirstName -Surname $hire.LastName `
            -DisplayName "$($hire.FirstName) $($hire.LastName)" `
            -SamAccountName $sam -UserPrincipalName "$sam@sonderenergy.internal" `
            -EmailAddress "$sam@sonderenergy.internal" `
            -Title $hire.Title -Description $hire.Title -Department $hire.Department `
            -Company "Sonder Energy Services" -Office "Houston" -Manager $hire.Manager `
            -Path $ou -AccountPassword $tempPassword -ChangePasswordAtLogon $true -Enabled $true

        Add-ADGroupMember -Identity "SG-$($hire.Department)" -Members $sam

        Write-Host "CREATED: $sam in $($hire.Department), added to SG-$($hire.Department)" -ForegroundColor Green
    }
}