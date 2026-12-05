#Requires -Version 7.0
<#
.SYNOPSIS
    Read-only Microsoft Entra ID access review reporting.
.DESCRIPTION
    Uses delegated Microsoft Graph permissions and produces six local CSV
    reports. Review indicators require human judgement. No access is changed.
    Scope: users, security groups, direct group memberships, returned group
    owners, directory role assignments and user sign-in activity.
    Does not assess resource/application permissions, PIM eligibility,
    nested group access or all effective privileges.
#>
[CmdletBinding()]
param(
    [string]$TenantId,
    [ValidateRange(1, 3650)]
    [int]$InactivityDays = 90,
    [string]$OutputRoot = (Join-Path $HOME 'IAM-Access-Review')
)

$ErrorActionPreference = 'Stop'

# Write the requested columns even when there are no records, and verify
# the row count before accepting the export. All reports remain local.
function Export-ReviewCsv {
    param(
        [AllowEmptyCollection()][object[]]$Rows,
        [string[]]$Columns,
        [string]$Path
    )
    if ($Rows.Count -eq 0) {
        ('"' + ($Columns -join '","') + '"') | Set-Content -LiteralPath $Path -Encoding utf8
    }
    else {
        $Rows | Select-Object -Property $Columns |
            Export-Csv -LiteralPath $Path -NoTypeInformation -Encoding utf8 -NoClobber
    }
    if (@(Import-Csv -LiteralPath $Path).Count -ne $Rows.Count) {
        throw "Export verification failed for $(Split-Path -Leaf $Path)."
    }
}

# Graph timestamps describe UTC instants. The SDK may return DateTime or
# DateTimeOffset values. Normalize them before comparison or export.
function ConvertTo-UtcDate {
    param($Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [DateTimeOffset]) { return $Value.UtcDateTime }
    if ($Value -isnot [DateTime]) { throw 'Unexpected Graph timestamp type.' }
    if ($Value.Kind -eq [DateTimeKind]::Unspecified) {
        return [DateTime]::SpecifyKind($Value, [DateTimeKind]::Utc)
    }
    return $Value.ToUniversalTime()
}

function Get-DirectoryObjectName {
    param($Object)
    if ($null -ne $Object -and $null -ne $Object.AdditionalProperties) {
        $name = $Object.AdditionalProperties['displayName']
        if (-not [string]::IsNullOrWhiteSpace($name)) { return $name }
    }
    return '(name not returned)'
}

$requiredScopes = @(
    'User.Read.All'
    'GroupMember.Read.All'
    'RoleManagement.Read.Directory'
    'AuditLog.Read.All'
)
# Standard identity scopes may accompany an interactive delegated session.
$allowedScopes = $requiredScopes + @('User.Read', 'openid', 'profile', 'email', 'offline_access')
$connected = $false
$staging = $null

try {
    # 01. Authentication and tenant validation
    foreach ($command in @('Connect-MgGraph', 'Get-MgContext', 'Disconnect-MgGraph',
            'Invoke-MgGraphRequest', 'Get-MgUser', 'Get-MgGroup', 'Get-MgGroupMember',
            'Get-MgGroupOwner', 'Get-MgRoleManagementDirectoryRoleAssignment',
            'Get-MgRoleManagementDirectoryRoleDefinition')) {
        if (-not (Get-Command $command -ErrorAction SilentlyContinue)) {
            throw "Microsoft Graph PowerShell SDK command missing: $command."
        }
    }
    if (Get-MgContext) {
        throw 'An existing Graph connection was found. Use a fresh PowerShell session for this review.'
    }
    if ([string]::IsNullOrWhiteSpace($TenantId)) {
        $TenantId = Read-Host 'Enter the target tenant ID'
    }
    $target = [guid]::Empty
    if (-not [guid]::TryParse($TenantId.Trim(), [ref]$target) -or $target -eq [guid]::Empty) {
        throw 'Enter a valid, non-empty tenant ID (GUID).'
    }
    Connect-MgGraph -TenantId ($target.ToString()) -Scopes $requiredScopes -ContextScope Process -NoWelcome
    $connected = $true
    $context = Get-MgContext
    if ($null -eq $context -or $context.TenantId -ne $target.ToString() -or
        $context.AuthType -ne 'Delegated' -or $context.ContextScope -ne 'Process') {
        throw 'Graph context validation failed. No directory data was collected.'
    }
    $missing = @($requiredScopes | Where-Object { $_ -notin $context.Scopes })
    $unexpected = @($context.Scopes | Where-Object { $_ -notin $allowedScopes })
    if ($missing.Count -gt 0) { throw "Required permissions missing: $($missing -join ', ')." }
    if ($unexpected.Count -gt 0) { throw "Unexpected permissions: $($unexpected -join ', '). Review consent before proceeding." }

    $me = Invoke-MgGraphRequest -Method GET -Uri 'https://graph.microsoft.com/v1.0/me?$select=id,displayName,userPrincipalName'
    if ([string]::IsNullOrWhiteSpace($me.id) -or [string]::IsNullOrWhiteSpace($me.userPrincipalName)) {
        throw 'Unable to verify the signed-in identity.'
    }
    Write-Host 'Tenant and read permissions validated.' -ForegroundColor Green
    # The account is shown locally for review. Do not publish its UPN.
    Write-Host "Signed-in identity: $($me.displayName) ($($me.userPrincipalName))"
    if ((Read-Host 'Is this the intended account? Type YES to continue') -ne 'YES') {
        throw 'Review cancelled before collecting directory data.'
    }

    # 02. User inventory and successful sign-in information
    Write-Host '[1/6] Collecting user inventory...'
    $users = @(Get-MgUser -All -Property Id,DisplayName,UserPrincipalName,AccountEnabled,UserType,CreatedDateTime,SignInActivity)
    $userReport = @(
        foreach ($user in $users) {
            [PSCustomObject]@{
                Id = $user.Id
                DisplayName = $user.DisplayName
                UserPrincipalName = $user.UserPrincipalName
                AccountEnabled = $user.AccountEnabled
                UserType = $user.UserType
                CreatedDateTimeUtc = $(if ($null -ne $user.CreatedDateTime) { (ConvertTo-UtcDate $user.CreatedDateTime).ToString('o') })
            }
        }
    )

    # 03. Security groups: descriptions express intent, not resource entitlement.
    Write-Host '[2/6] Collecting security groups...'
    $allGroups = @(Get-MgGroup -All -Property Id,DisplayName,Description,SecurityEnabled,GroupTypes)
    if (@($allGroups | Where-Object { $null -eq $_.SecurityEnabled }).Count -gt 0) {
        throw 'Group type information was incomplete.'
    }
    $groups = @($allGroups | Where-Object SecurityEnabled -eq $true)
    $groupReport = @(
        foreach ($group in $groups) {
            [PSCustomObject]@{
                Id = $group.Id
                DisplayName = $group.DisplayName
                Description = $group.Description
                SecurityEnabled = $group.SecurityEnabled
                GroupTypes = $group.GroupTypes -join '; '
                DescriptionMissing = [string]::IsNullOrWhiteSpace($group.Description)
            }
        }
    )

    # 04. Direct memberships. Use unique object IDs, not display names.
    Write-Host '[3/6] Collecting direct group memberships...'
    $memberships = @(
        foreach ($group in $groups) {
            foreach ($member in (Get-MgGroupMember -GroupId $group.Id -All)) {
                [PSCustomObject]@{
                    GroupId = $group.Id
                    GroupName = $group.DisplayName
                    MemberId = $member.Id
                    MemberName = Get-DirectoryObjectName $member
                    MemberType = $member.AdditionalProperties['@odata.type']
                }
            }
        }
    )
    $membershipCounts = @{}
    foreach ($entry in ($memberships | Group-Object MemberId)) {
        $membershipCounts[$entry.Name] = $entry.Count
    }
    $membershipReport = @(
        $memberships | Select-Object -Property *,@{Name='DirectGroupCount';Expression={$membershipCounts[$_.MemberId]}},
            @{Name='MultipleGroups';Expression={$membershipCounts[$_.MemberId] -gt 1}}
    )

    # 05. Directory role assignments; role definitions supply the actual role.
    Write-Host '[4/6] Collecting directory role assignments...'
    $roles = @(Get-MgRoleManagementDirectoryRoleAssignment -All -ExpandProperty 'principal')
    $roleDefinitions = @(Get-MgRoleManagementDirectoryRoleDefinition -All)
    $definitionsById = @{}
    foreach ($definition in $roleDefinitions) { $definitionsById[$definition.Id] = $definition }
    # Microsoft Entra built-in Global Administrator role template ID (not a tenant ID).
    $globalAdminTemplate = '62e90394-69f5-4237-9190-012177145e10'
    $roleReport = @(
        foreach ($assignment in $roles) {
            $definition = $definitionsById[$assignment.RoleDefinitionId]
            if ($null -eq $definition) { throw 'A directory role definition could not be resolved.' }
            [PSCustomObject]@{
                PrincipalId = $assignment.PrincipalId
                Account = Get-DirectoryObjectName $assignment.Principal
                RoleDefinitionId = $assignment.RoleDefinitionId
                Role = $definition.DisplayName
                DirectoryScopeId = $assignment.DirectoryScopeId
                AppScopeId = $assignment.AppScopeId
                IsGlobalAdministrator = ($definition.Id -eq $globalAdminTemplate -or ($definition.IsBuiltIn -eq $true -and $definition.TemplateId -eq $globalAdminTemplate))
            }
        }
    )

    # 06. Group ownership. Graph v1.0 may omit service principal owners.
    Write-Host '[5/6] Collecting group ownership...'
    $groupOwners = @(
        foreach ($group in $groups) {
            $owners = @(Get-MgGroupOwner -GroupId $group.Id -All)
            [PSCustomObject]@{
                GroupId = $group.Id
                GroupName = $group.DisplayName
                OwnerCount = $owners.Count
                OwnerIds = ($owners | ForEach-Object { $_.Id }) -join '; '
                Owners = ($owners | ForEach-Object { Get-DirectoryObjectName $_ }) -join '; '
                OwnerStatus = $(if ($owners.Count -eq 0) { 'No owner returned - verify' } else { 'Owner returned' })
            }
        }
    )

    # 07. Sign-in assessment. A missing date is unknown, not proof of inactivity.
    Write-Host '[6/6] Assessing sign-in activity...'
    $cutoff = [DateTime]::UtcNow.AddDays(-$InactivityDays)
    $signInReport = @(
        foreach ($user in $users) {
            $lastAttempt = ConvertTo-UtcDate $user.SignInActivity.LastSignInDateTime
            $lastSuccessful = ConvertTo-UtcDate $user.SignInActivity.LastSuccessfulSignInDateTime
            $status = if ($null -eq $lastSuccessful -or $lastSuccessful.Year -eq 1) {
                'No recorded successful sign-in'
            }
            elseif ($lastSuccessful -lt $cutoff) { 'Potential stale account' }
            else { 'Recent successful sign-in' }
            [PSCustomObject]@{
                UserId = $user.Id
                DisplayName = $user.DisplayName
                AccountEnabled = $user.AccountEnabled
                CreatedDateUtc = $(if ($null -ne $user.CreatedDateTime) { (ConvertTo-UtcDate $user.CreatedDateTime).ToString('o') })
                LastInteractiveAttemptUtc = $(if ($null -ne $lastAttempt -and $lastAttempt.Year -gt 1) { $lastAttempt.ToString('o') })
                LastSuccessfulUtc = $(if ($null -ne $lastSuccessful -and $lastSuccessful.Year -gt 1) { $lastSuccessful.ToString('o') })
                InactivityThresholdDays = $InactivityDays
                ActivityStatus = $status
            }
        }
    )

    # 08. Export only after every query succeeds; failed exports stay marked partial.
    $runName = 'Run-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + ([guid]::NewGuid().ToString('N').Substring(0,8))
    $OutputRoot = [System.IO.Path]::GetFullPath($OutputRoot)
    $finalPath = Join-Path $OutputRoot $runName
    $staging = Join-Path $OutputRoot ('.' + $runName + '-partial')
    New-Item -ItemType Directory -Path $staging -Force | Out-Null

    Export-ReviewCsv -Rows $userReport -Columns Id,DisplayName,UserPrincipalName,AccountEnabled,UserType,CreatedDateTimeUtc -Path (Join-Path $staging 'Users.csv')
    Export-ReviewCsv -Rows $groupReport -Columns Id,DisplayName,Description,SecurityEnabled,GroupTypes,DescriptionMissing -Path (Join-Path $staging 'Groups.csv')
    Export-ReviewCsv -Rows $membershipReport -Columns GroupId,GroupName,MemberId,MemberName,MemberType,DirectGroupCount,MultipleGroups -Path (Join-Path $staging 'Group-Memberships.csv')
    Export-ReviewCsv -Rows $roleReport -Columns PrincipalId,Account,RoleDefinitionId,Role,DirectoryScopeId,AppScopeId,IsGlobalAdministrator -Path (Join-Path $staging 'Directory-Roles.csv')
    Export-ReviewCsv -Rows $groupOwners -Columns GroupId,GroupName,OwnerCount,OwnerIds,Owners,OwnerStatus -Path (Join-Path $staging 'Group-Owners.csv')
    Export-ReviewCsv -Rows $signInReport -Columns UserId,DisplayName,AccountEnabled,CreatedDateUtc,LastInteractiveAttemptUtc,LastSuccessfulUtc,InactivityThresholdDays,ActivityStatus -Path (Join-Path $staging 'Sign-in-Activity.csv')

    Move-Item -LiteralPath $staging -Destination $finalPath
    $staging = $null

    # 09. Console summary: observations, not automatic access decisions.
    Write-Host "`nAccess Review Summary" -ForegroundColor Cyan
    [PSCustomObject]@{
        TotalUsers = $users.Count
        EnabledAccounts = @($users | Where-Object AccountEnabled -eq $true).Count
        SecurityGroups = $groups.Count
        DirectGroupMemberships = $memberships.Count
        PrincipalsInMultipleGroups = @($membershipCounts.Values | Where-Object { $_ -gt 1 }).Count
        DirectoryRoleAssignments = $roleReport.Count
        GlobalAdminAssignments = @($roleReport | Where-Object IsGlobalAdministrator -eq $true).Count
        GroupsWithNoReturnedOwners = @($groupOwners | Where-Object OwnerCount -eq 0).Count
        GroupsWithoutDescription = @($groupReport | Where-Object DescriptionMissing -eq $true).Count
        RecentSuccessfulSignIn = @($signInReport | Where-Object ActivityStatus -eq 'Recent successful sign-in').Count
        NoRecordedSuccessfulSignIn = @($signInReport | Where-Object ActivityStatus -eq 'No recorded successful sign-in').Count
        PotentialStaleAccounts = @($signInReport | Where-Object ActivityStatus -eq 'Potential stale account').Count
        InactivityThresholdDays = $InactivityDays
    } | Format-List
    Write-Host 'Six CSV reports exported and record counts verified.' -ForegroundColor Green
    Write-Host "Reports saved locally: $finalPath"
    Write-Host 'Review indicators require human verification. No directory changes were made.'
    Write-Warning 'Graph v1.0 may omit service principal memberships and owners. Hidden memberships, nested access, PIM eligibility and resource permissions are outside this review.'
}
catch {
    if ($staging -and (Test-Path -LiteralPath $staging)) {
        Write-Warning 'An incomplete export remains in a folder marked partial. Do not use it as a completed review.'
    }
    throw "Access review failed: $($_.Exception.Message)"
}
finally {
    if ($connected) {
        try { Disconnect-MgGraph | Out-Null }
        catch { Write-Warning 'Unable to disconnect Graph. Close this PowerShell session.' }
    }
}
