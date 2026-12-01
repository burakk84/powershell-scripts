#requires -Modules ActiveDirectory

[CmdletBinding()]
param(
    [ValidateRange(1, 3650)]
    [int]$InactiveDays = 90,

    [ValidateRange(1, 365)]
    [int]$PasswordExpiryDays = 14,

    [string]$SearchBase,

    [string]$Server,

    [string]$OutputDirectory = (Join-Path $PSScriptRoot 'Reports')
)

# Read-only account review. This script does not unlock, disable, modify, or
# delete directory objects. Reports may contain sensitive account information.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function ConvertFrom-PasswordExpiryFileTime {
    param([object]$FileTime)

    if ($null -eq $FileTime) { return $null }

    try {
        $value = [Int64]$FileTime
        if ($value -le 0) { return $null }
        return [DateTime]::FromFileTimeUtc($value).ToLocalTime()
    }
    catch {
        # AD can return a sentinel value when no usable expiry date exists.
        return $null
    }
}

$adCommonParameters = @{ ErrorAction = 'Stop' }
if (-not [string]::IsNullOrWhiteSpace($Server)) {
    $adCommonParameters.Server = $Server
}

$domain = Get-ADDomain @adCommonParameters
$now = Get-Date
$inactiveCutoff = $now.AddDays(-$InactiveDays)
$passwordExpiryCutoff = $now.AddDays($PasswordExpiryDays)

$userProperties = @(
    'Department'
    'LastLogonDate'
    'LockedOut'
    'MemberOf'
    'PasswordExpired'
    'PasswordNeverExpires'
    'AdminCount'
    'msDS-UserPasswordExpiryTimeComputed'
)
$userQuery = @{
    Filter      = '*'
    Properties  = $userProperties
    ErrorAction = 'Stop'
}
if (-not [string]::IsNullOrWhiteSpace($SearchBase)) {
    $userQuery.SearchBase = $SearchBase
}
if (-not [string]::IsNullOrWhiteSpace($Server)) {
    $userQuery.Server = $Server
}
$users = @(Get-ADUser @userQuery)

$groupQuery = @{
    Filter      = '*'
    Properties  = @('Name', 'DistinguishedName', 'SID')
    ErrorAction = 'Stop'
}
if (-not [string]::IsNullOrWhiteSpace($Server)) {
    $groupQuery.Server = $Server
}
$groups = @(Get-ADGroup @groupQuery)

$groupBySid = @{}
$groupNameByDn = @{}
foreach ($group in $groups) {
    if ($null -ne $group.SID) {
        $groupBySid[$group.SID.Value] = $group
    }
    if (-not [string]::IsNullOrWhiteSpace($group.DistinguishedName)) {
        $groupNameByDn[$group.DistinguishedName] = $group.Name
    }
}

# Resolve well-known privileged group SIDs so localized display names do not
# affect the standard groups. DnsAdmins is included by its well-known name.
$domainSid = $domain.DomainSID.Value
$privilegedGroupSids = @(
    'S-1-5-32-544'          # Built-in Administrators
    'S-1-5-32-548'          # Account Operators
    'S-1-5-32-549'          # Server Operators
    'S-1-5-32-550'          # Print Operators
    'S-1-5-32-551'          # Backup Operators
    "$domainSid-512"        # Domain Admins
    "$domainSid-518"        # Schema Admins
    "$domainSid-519"        # Enterprise Admins (when present in this domain)
    "$domainSid-520"        # Group Policy Creator Owners
)
$privilegedGroupsByDn = @{}
foreach ($sid in $privilegedGroupSids) {
    if ($groupBySid.ContainsKey($sid)) {
        $group = $groupBySid[$sid]
        $privilegedGroupsByDn[$group.DistinguishedName] = $group
    }
}
foreach ($group in $groups) {
    if ($group.Name -eq 'DnsAdmins') {
        $privilegedGroupsByDn[$group.DistinguishedName] = $group
    }
}
$privilegedGroups = @($privilegedGroupsByDn.Values | Sort-Object Name)

$userBySid = @{}
foreach ($user in $users) {
    if ($null -ne $user.SID) {
        $userBySid[$user.SID.Value] = $user
    }
}

$privilegedMembershipBySid = @{}
foreach ($group in $privilegedGroups) {
    $memberQuery = @{
        Identity    = $group
        Recursive   = $true
        ErrorAction = 'Stop'
    }
    if (-not [string]::IsNullOrWhiteSpace($Server)) {
        $memberQuery.Server = $Server
    }

    try {
        $members = @(Get-ADGroupMember @memberQuery)
    }
    catch {
        throw "Could not read membership for privileged group '$($group.Name)'. No report was written. $($_.Exception.Message)"
    }

    foreach ($member in $members) {
        if ($member.ObjectClass -ne 'user' -or $null -eq $member.SID) { continue }

        $memberSid = $member.SID.Value
        if (-not $userBySid.ContainsKey($memberSid)) { continue }

        if (-not $privilegedMembershipBySid.ContainsKey($memberSid)) {
            $privilegedMembershipBySid[$memberSid] = [System.Collections.Generic.List[string]]::new()
        }
        if (-not $privilegedMembershipBySid[$memberSid].Contains($group.Name)) {
            $privilegedMembershipBySid[$memberSid].Add($group.Name)
        }
    }
}

$reportRows = @(
foreach ($user in $users) {
    $sid = $user.SID.Value
    $lastLogon = $user.LastLogonDate
    $expiryDate = $null
    if (-not $user.PasswordNeverExpires) {
        $expiryDate = ConvertFrom-PasswordExpiryFileTime -FileTime $user.'msDS-UserPasswordExpiryTimeComputed'
    }

    $daysSinceLastLogon = $null
    if ($null -ne $lastLogon) {
        $daysSinceLastLogon = [int][Math]::Floor(($now - $lastLogon).TotalDays)
    }

    $daysUntilPasswordExpiry = $null
    if ($null -ne $expiryDate) {
        $daysUntilPasswordExpiry = [int][Math]::Ceiling(($expiryDate - $now).TotalDays)
    }

    $directGroupDns = @($user.MemberOf | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $directGroupNames = @(
        $directGroupDns | ForEach-Object {
            if ($groupNameByDn.ContainsKey($_)) { $groupNameByDn[$_] } else { $_ }
        } | Sort-Object -Unique
    )

    $privilegedGroupNames = @()
    if ($privilegedMembershipBySid.ContainsKey($sid)) {
        $privilegedGroupNames = @($privilegedMembershipBySid[$sid] | Sort-Object -Unique)
    }

    $isInactive = [bool]($user.Enabled -and $null -ne $lastLogon -and $lastLogon -lt $inactiveCutoff)
    $hasNoRecordedLogon = [bool]($user.Enabled -and $null -eq $lastLogon)
    $passwordExpired = [bool]($user.PasswordExpired -or ($null -ne $expiryDate -and $expiryDate -lt $now))
    $passwordExpiringSoon = [bool]($null -ne $expiryDate -and $expiryDate -ge $now -and $expiryDate -le $passwordExpiryCutoff)
    $disabledAccountRetainsGroups = [bool](-not $user.Enabled -and $directGroupDns.Count -gt 0)
    $missingDepartment = [bool]([string]::IsNullOrWhiteSpace([string]$user.Department))
    $adminCountProtected = [bool]($user.AdminCount -eq 1)

    $findings = [System.Collections.Generic.List[string]]::new()
    if ($isInactive) { $findings.Add("Inactive for at least $InactiveDays days") }
    if ($hasNoRecordedLogon) { $findings.Add('No recorded logon') }
    if ($user.LockedOut) { $findings.Add('Locked out') }
    if ($passwordExpired) { $findings.Add('Password expired') }
    elseif ($passwordExpiringSoon) { $findings.Add("Password expires within $PasswordExpiryDays days") }
    if ($privilegedGroupNames.Count -gt 0) { $findings.Add('Privileged group membership') }
    if ($disabledAccountRetainsGroups) { $findings.Add('Disabled account has direct group memberships') }
    if ($missingDepartment) { $findings.Add('Department missing') }
    if ($adminCountProtected) { $findings.Add('AdminCount=1; verify current access') }

    $organizationalUnitPath = $user.DistinguishedName -replace '^[^,]+,', ''
    [pscustomobject]@{
        Name                            = $user.Name
        SamAccountName                  = $user.SamAccountName
        UserPrincipalName               = $user.UserPrincipalName
        Enabled                         = [bool]$user.Enabled
        LockedOut                       = [bool]$user.LockedOut
        Department                      = $user.Department
        LastLogonDate                   = $lastLogon
        DaysSinceLastLogon              = $daysSinceLastLogon
        PasswordExpiryDate              = $expiryDate
        DaysUntilPasswordExpiry         = $daysUntilPasswordExpiry
        IsInactive                      = $isInactive
        HasNoRecordedLogon              = $hasNoRecordedLogon
        PasswordExpired                 = $passwordExpired
        PasswordExpiringSoon             = $passwordExpiringSoon
        AdminCountProtected             = $adminCountProtected
        PrivilegedGroupMemberships      = ($privilegedGroupNames -join '; ')
        DirectGroupMemberships          = ($directGroupNames -join '; ')
        DisabledAccountRetainsGroups    = $disabledAccountRetainsGroups
        MissingDepartment               = $missingDepartment
        OrganizationalUnitPath          = $organizationalUnitPath
        Findings                        = $(if ($findings.Count -gt 0) { $findings -join '; ' } else { 'None' })
    }
}
)

if (-not (Test-Path -LiteralPath $OutputDirectory)) {
    New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
}

$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$csvPath = Join-Path $OutputDirectory "AD-Audit-$timestamp.csv"
$htmlPath = Join-Path $OutputDirectory "AD-Audit-$timestamp.html"
$reportRows | Export-Csv -LiteralPath $csvPath -NoTypeInformation -Encoding UTF8

$summary = @(
    [pscustomobject]@{ Check = 'Users scanned'; Count = $reportRows.Count }
    [pscustomobject]@{ Check = "Enabled accounts inactive for $InactiveDays+ days"; Count = @($reportRows | Where-Object IsInactive).Count }
    [pscustomobject]@{ Check = 'Enabled accounts with no recorded logon'; Count = @($reportRows | Where-Object HasNoRecordedLogon).Count }
    [pscustomobject]@{ Check = 'Locked accounts'; Count = @($reportRows | Where-Object LockedOut).Count }
    [pscustomobject]@{ Check = 'Expired passwords'; Count = @($reportRows | Where-Object PasswordExpired).Count }
    [pscustomobject]@{ Check = "Passwords expiring within $PasswordExpiryDays days"; Count = @($reportRows | Where-Object PasswordExpiringSoon).Count }
    [pscustomobject]@{ Check = 'Accounts in recognized privileged groups'; Count = @($reportRows | Where-Object { -not [string]::IsNullOrWhiteSpace($_.PrivilegedGroupMemberships) }).Count }
    [pscustomobject]@{ Check = 'Disabled accounts retaining direct group memberships'; Count = @($reportRows | Where-Object DisabledAccountRetainsGroups).Count }
    [pscustomobject]@{ Check = 'Accounts missing department'; Count = @($reportRows | Where-Object MissingDepartment).Count }
)

$summaryHtml = $summary | ConvertTo-Html -Fragment
$accountsForReview = @($reportRows | Where-Object { $_.Findings -ne 'None' })
if ($accountsForReview.Count -gt 0) {
    $reviewHtml = $accountsForReview |
        Select-Object Name, SamAccountName, Enabled, LockedOut, Department, LastLogonDate,
            PasswordExpiryDate, PrivilegedGroupMemberships, DisabledAccountRetainsGroups, Findings |
        ConvertTo-Html -Fragment
}
else {
    $reviewHtml = '<p>No accounts matched the review checks.</p>'
}

$escapedDomain = [System.Net.WebUtility]::HtmlEncode($domain.DNSRoot)
$html = @"
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Active Directory Account Audit</title>
  <style>
    body { font-family: Segoe UI, Arial, sans-serif; color: #1f2937; margin: 2rem; }
    h1, h2 { color: #17365d; }
    p { line-height: 1.5; }
    table { border-collapse: collapse; width: 100%; margin: 1rem 0 2rem; }
    th, td { border: 1px solid #d1d5db; padding: .55rem; text-align: left; vertical-align: top; }
    th { background: #eaf0f8; }
    tr:nth-child(even) { background: #f8fafc; }
    .notice { background: #fff7ed; border-left: 4px solid #f59e0b; padding: .75rem 1rem; }
  </style>
</head>
<body>
  <h1>Active Directory Account Audit</h1>
  <p>Domain: <strong>$escapedDomain</strong> · Generated: $($now.ToString('yyyy-MM-dd HH:mm:ss zzz'))</p>
  <p class="notice">Read-only review. Findings are indicators for an administrator to verify; they do not automatically prove an account is unsafe.</p>
  <h2>Summary</h2>
  $summaryHtml
  <h2>Accounts requiring review</h2>
  $reviewHtml
</body>
</html>
"@
$html | Set-Content -LiteralPath $htmlPath -Encoding UTF8

Write-Host "Users scanned: $($reportRows.Count)"
Write-Host "CSV report: $csvPath"
Write-Host "HTML report: $htmlPath"
Write-Host 'The reports can contain sensitive account information. Keep them out of public repositories.'
