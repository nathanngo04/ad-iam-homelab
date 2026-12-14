# stale-accounts.ps1
# Finds enabled employee accounts with no sign-in in the last 30 days (or never), excluding accounts newer than 14 days

$staleDays = 30
$graceDays = 14
$cutoff = (Get-Date).AddDays(-$staleDays)
$grace  = (Get-Date).AddDays(-$graceDays)
$ou = "OU=Users,OU=SonderEnergy,DC=sonderenergy,DC=internal"

# --- Section 1: Find stale accounts ---
$stale = Get-ADUser -Filter 'Enabled -eq $true' -SearchBase $ou -Properties LastLogonDate, whenCreated, Department |
    Where-Object { $_.whenCreated -lt $grace -and (-not $_.LastLogonDate -or $_.LastLogonDate -lt $cutoff) } |
    Select-Object Name, SamAccountName, Department, LastLogonDate, whenCreated |
    Sort-Object LastLogonDate

# --- Section 2: Show and export the report ---
$stale | Format-Table -AutoSize
$stale | Export-Csv -Path "C:\Scripts\stale-accounts-report.csv" -NoTypeInformation
Write-Host "Found $($stale.Count) stale account(s). Report saved to C:\Scripts\stale-accounts-report.csv" -ForegroundColor Yellow