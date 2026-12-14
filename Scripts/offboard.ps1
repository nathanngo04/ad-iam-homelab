# offboard.ps1
# Offboards a departing employee: disable, document, remove access, move to DisabledUsers
# Usage: C:\Scripts\offboard.ps1 -User first.last

param(
    [Parameter(Mandatory)]
    [string]$User
)

# --- Section 1: Make sure the account exists ---
$account = Get-ADUser -Filter "SamAccountName -eq '$User'" -Properties MemberOf
if (-not $account) {
    Write-Host "ERROR: $User not found. Nothing changed." -ForegroundColor Red
    return
}

# --- Section 2: Record current groups (audit trail) ---
$groups = $account.MemberOf
$groupNames = ($groups | ForEach-Object { (Get-ADGroup $_).Name }) -join "; "
$today = Get-Date -Format "MM/dd/yyyy"
Add-Content -Path "C:\Scripts\offboard-log.txt" -Value "$today | $User | groups removed: $groupNames"

# --- Section 3: Disable and document ---
Disable-ADAccount -Identity $User
Set-ADUser -Identity $User -Description "Disabled $today - left company"

# --- Section 4: Remove group access ---
foreach ($g in $groups) {
    Remove-ADGroupMember -Identity $g -Members $User -Confirm:$false
}

# --- Section 5: Move to DisabledUsers ---
$account | Move-ADObject -TargetPath "OU=DisabledUsers,OU=SonderEnergy,DC=sonderenergy,DC=internal"

# --- Section 6: Verify ---
Get-ADUser -Identity $User -Properties Description, MemberOf | Select-Object Name, Enabled, Description, MemberOf, DistinguishedName
Write-Host "DONE: $User offboarded. Groups logged to C:\Scripts\offboard-log.txt" -ForegroundColor Green