# Microsoft Entra ID | Access Review Automation

Read-only access review reporting using **PowerShell** and the **Microsoft Graph SDK**.

Designed to automate identity data collection, identify potential access risks and support access governance decisions.

<BR>

**Technical Stack:** Microsoft Entra ID · Microsoft Graph API · Microsoft Graph SDK · PowerShell 7

<br>

## What This Is

The access review is structured around six checks:

| Review Area | Purpose | Output |
|---|---|---|
| User Inventory | Account status, identity type and creation date | `Users.csv` |
| Security Groups | Group purpose and configuration | `Groups.csv` |
| Group Memberships | Access assignments and overlapping memberships | `Group-Memberships.csv` |
| Privileged Access | Directory role assignments and privilege scope | `Directory-Roles.csv` |
| Group Ownership | Missing owners and accountability gaps | `Group-Owners.csv` |
| Sign-in Activity | Inactive accounts and missing sign-in records | `Sign-in-Activity.csv` |
