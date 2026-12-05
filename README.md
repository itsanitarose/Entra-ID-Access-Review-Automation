# Microsoft Entra ID | Access Review Automation

A reusable, read-only PowerShell and Microsoft Graph tool that collects identity data, flags potential access risks and exports six structured CSV reports.

<br>

**Technical Stack:** Microsoft Entra ID · Microsoft Graph PowerShell SDK · PowerShell 7

<br>

## Findings and Recommendations

| Severity | Finding | Why it matters | Recommended fix |
|---|---|---|---|
| High | Two permanent Global Administrator assignments | Compromise of either account could expose the entire directory. | Review the need for each assignment. Use narrower roles and time-limited privileges while preserving emergency access. |
| Medium | Both security groups have no assigned owners | No designated group owner is accountable for membership reviews. | Assign approved owners and conduct quarterly reviews. |
| Low | Five enabled accounts have no recorded successful sign-in | Unused accounts could retain unnecessary access. | Confirm continued need. Do not classify recently created test accounts as stale. |

<br>

## Review Summary

We found two accounts with permanent Global Administrator privileges and two security groups without assigned owners. Five enabled accounts had no recorded successful sign-in, but they were recently created test accounts.

The main concerns are standing administrative privileges and gaps in group accountability. We recommend reviewing administrative access, introducing time-limited privileges where appropriate, assigning group owners and conducting quarterly access reviews.

<br>

## Lab Environment

Existing Microsoft Entra ID lab previously configured for cloud identity administration and [Conditional Access policy design](https://github.com/itsanitarose/Entra-ID-Conditional-Access).

- Five simulated employee accounts
- Two administrator accounts
- Two security groups: `Finance-Readers` and `HR-Admins`

<br>

## Access Review Checks

| Review Area | Output |
|---|---|
| User Inventory | [Users.csv](csv-reports/Users.csv) |
| Security Groups | [Groups.csv](csv-reports/Groups.csv) |
| Group Memberships | [Group-Memberships.csv](csv-reports/Group-Memberships.csv) |
| Privileged Access | [Directory-Roles.csv](csv-reports/Directory-Roles.csv) |
| Group Ownership | [Group-Owners.csv](csv-reports/Group-Owners.csv) |
| Sign-in Activity | [Sign-in-Activity.csv](csv-reports/Sign-in-Activity.csv) |

<br>

*All CSV reports are sanitised copies of the actual automation output, with personal identifiers replaced and timestamps reduced to dates.*

<br>

## Architecture

```mermaid
flowchart TD
    A[IAM Analyst] --> B
    subgraph PS[PowerShell Environment]
        B[Access-Review.ps1] <--> C[Microsoft Graph SDK]
    end
    C <-->|Delegated authentication| D[Microsoft Identity Platform]
    C <-->|Read requests and responses| E[Microsoft Graph API]
    E <--> F[Microsoft Entra ID]
    B --> G[CSV Reports]
    G --> H[Access Risk Assessment]
```

<br>

## Execution and Validation

Successfully reviewed 7 users, 2 security groups, 5 direct memberships and 2 directory role assignments. All six CSV exports were verified.

![Execution Results](screenshoots/11-Automation-Execution.png)

Privileged access and group ownership findings were cross-checked in the Entra portal.

[Role Assignments](screenshoots/14-Privileged-Access-Validation.png) · [HR Ownership](screenshoots/12-HR-Group-Ownership-Validation.png) · [Finance Ownership](screenshoots/13-Finance-Group-Ownership-Validation.png)

<br>

## Engineering Safeguards

| Control | Purpose |
|---|---|
| Tenant validation | Prevent queries against the wrong directory. |
| Delegated permission validation | Reject missing or unexpected Graph permissions. |
| Session validation | Prevent reuse of an existing Graph connection. |
| Identity confirmation | Require confirmation of the signed-in account before data collection. |
| Object ID matching | Avoid incorrect identity matching caused by duplicate display names. |
| Error handling | Prevent failed queries from producing misleading review results. |
| Configurable inactivity threshold | Support different organisational access review requirements. |

The script correctly stopped execution when an existing Graph connection was detected.

[Session safeguard test](screenshoots/10-Existing-Session-Safeguard.png)

<br>

## Microsoft Graph Permissions

The script uses delegated authentication with the following read permissions:

| Permission | Purpose |
|---|---|
| `User.Read.All` | Read user account information |
| `GroupMember.Read.All` | Read groups, memberships and owners |
| `RoleManagement.Read.Directory` | Read directory role definitions and assignments |
| `AuditLog.Read.All` | Retrieve sign-in activity |

Access remains subject to the signed-in identity's authorisation.

<br>

## Quick Start

Requires PowerShell 7, Microsoft Graph PowerShell SDK and an authorised Entra ID account. Sign-in activity requires Entra ID P1 or P2.

<br>

Disconnect any existing Graph connection before running:

```powershell
.\Access-Review.ps1
```

**Default inactivity threshold:** 90 days, configurable using `-InactivityDays`.

<br>

## Limitations

The review does not verify who is responsible for each account, access inherited through other groups, permissions within applications or resources, hidden group memberships, or roles users are eligible to activate through PIM.

Microsoft Graph v1.0 may also leave out some application identities when reporting group members and owners.

<br>

## Reflections

The most valuable part for me was building the automation step by step. Testing each query helped me see how PowerShell, the Microsoft Graph SDK, the API and my signed-in identity work together.

I also realised how much technical distinctions matter: delegated permissions versus directory roles, group membership versus actual resource access, and missing data versus a failed query.

From an engineering point of view, getting these details right matters. If I build a misunderstanding into the script, that same mistake will be repeated every single time it runs. The reliability of the results depends on how well I understand what I am asking the system to do.
