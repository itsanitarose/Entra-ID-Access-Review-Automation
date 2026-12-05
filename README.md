# Microsoft Entra ID | Access Review Automation

**PowerShell** and **Microsoft Graph automation** for identity and access review reporting in Microsoft Entra ID.

A reusable, read-only PowerShell tool that connects to Microsoft Graph, collects identity data, flags potential access risks and generates six structured CSV reports.

<br>

**Technical Stack:** Microsoft Entra ID · Microsoft Graph API · Microsoft Graph PowerShell SDK · PowerShell 7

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

The script retrieves identity data through Microsoft Graph,
processes it locally and exports structured reports for review.
```
