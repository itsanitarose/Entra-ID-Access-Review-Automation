# Microsoft Entra ID | Access Review Automation

**PowerShell** and **Microsoft Graph automation** for identity and access review reporting in Microsoft Entra ID.

A reusable, read-only PowerShell tool that connects to Microsoft Graph, collects identity data, flags potential access risks and generates six structured CSV reports.

<br>

**Technical Stack:** Microsoft Entra ID · Microsoft Graph API · Microsoft Graph PowerShell SDK · PowerShell 7

<BR>

## Lab Environment

The access review was conducted in an existing Microsoft Entra ID lab previously configured for cloud identity administration and Conditional Access policy design.

The environment consists of:

- Five simulated employee accounts.
- Two administrator accounts.
- Two security groups: `Finance-Readers` and `HR-Admins`.

The review examines existing identity and access assignments to identify potential excessive privileges, ownership gaps and inactive accounts, without modifying the directory.

<br>

## Access Review Checks

The tool performs six checks across Microsoft Entra ID:

| Review Area | Purpose | Output |
|---|---|---|
| User Inventory | Account status, identity type and creation date | [Users.csv](csv-reports/Users.csv) |
| Security Groups | Group purpose and configuration | [Groups.csv](csv-reports/Groups.csv) |
| Group Memberships | Direct memberships and overlapping access | [Group-Memberships.csv](csv-reports/Group-Memberships.csv) |
| Privileged Access | Directory role assignments and privilege scope | [Directory-Roles.csv](csv-reports/Directory-Roles.csv) |
| Group Ownership | Missing owners and accountability gaps | [Group-Owners.csv](csv-reports/Group-Owners.csv) |
| Sign-in Activity | Potential stale accounts and missing sign-in records | [Sign-in-Activity.csv](csv-reports/Sign-in-Activity.csv) |

All reports are sanitised copies of the actual automation output.

<BR>

## Architecture

```mermaid
flowchart TD
    A[IAM Analyst] --> B[Access-Review.ps1]

    subgraph P[PowerShell Environment]
        B <--> C[Microsoft Graph SDK]
    end

    C <-->|Delegated authentication| D[Microsoft Identity Platform]
    C <-->|Read requests and responses| E[Microsoft Graph API]
    E <--> F[Microsoft Entra ID]

    B --> G[CSV Reports]
    G --> H[Access Risk Assessment]
```

<br>

## Execution Results

The individual Microsoft Graph queries were tested independently before being consolidated into a reusable PowerShell script.

The automated review successfully examined:

| Review Area | Records |
|---|---:|
| User accounts | 7 |
| Security groups | 2 |
| Direct group memberships | 5 |
| Directory role assignments | 2 |


<br>

![Automation Execution](screenshoots/11-Automation-Execution.png)


All six CSV reports were exported and their record counts verified against the collected data.



[PowerShell Script](Access-Review.ps1) · [CSV Reports](csv-reports/)

<br>

## Portal Validation

Key findings were cross-checked against the Microsoft Entra admin portal.

| Validation | Confirmed result | Evidence |
|---|---|---|
| Privileged access | Two active, direct and permanent Global Administrator assignments | [Role assignments](screenshoots/14-Privileged-Access-Validation.png) |
| HR-Admins | No assigned owners | [Group ownership](screenshoots/12-HR-Group-Ownership-Validation.png) |
| Finance-Readers | No assigned owners | [Group ownership](screenshoots/13-Finance-Group-Ownership-Validation.png) |


<br>

## Findings and Recommendations

| Severity | Finding | Why it matters | Recommended fix |
|---|---|---|---|
| **High** | Two permanent, tenant-wide Global Administrator assignments | If either account is compromised, the whole directory is exposed to admin changes. | Review why each assignment exists. Use narrower admin roles and time-limited privileges where possible, and preserve emergency access. |
| **Medium** | Both security groups have no assigned owners | No designated group owner is accountable for membership or whether access is still needed. | Assign approved owners and run quarterly membership reviews. |
| **Low** | Five enabled accounts have no recorded successful sign-in | Unused accounts can pile up and retain unnecessary access. | Confirm each account is still needed and recheck activity against the 90-day threshold. Don't label recently created test accounts as stale solely because they have no recorded successful sign-ins. |

### Review Summary

We found two accounts with permanent Global Administrator privileges and two security groups without assigned owners. Five enabled accounts had no recorded successful sign-in, although none met the 90-day inactivity threshold.

The main concerns are standing administrative privileges and gaps in group accountability. We recommend reviewing administrative access, introducing time-limited privileges where appropriate, assigning group owners and conducting quarterly access reviews.

<br>


<br>

## Execution and Validation

The Microsoft Graph queries were first tested individually to establish a baseline for the automated results.

The script reproduced the findings across seven user accounts, two security groups, five direct group memberships and two Global Administrator assignments.

All six CSV reports were exported and re-imported to verify record counts against the collected data.

<br>

![Automation Execution](screenshoots/11-Automation-Execution.png)

**Execution status:** Successful · Read-only · Export verified

[View PowerShell Script](Access-Review.ps1)
