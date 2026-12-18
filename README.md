# CyberOps Decentralized Policy Framework

SNA Lab (IT-454L). GPO alternative using GitHub, PowerShell, Terraform and MikroTik.

| Member | IP | Work |
|---|---|---|
| 1 | 192.168.88.10 | `q1-mikrotik/` gateway, DHCP, DNS, NAT, port forward |
| 2 | 192.168.88.11 | `q2-terraform/` IIS, NTFS, backup |
| 3 | 192.168.88.12 | `q3-route1/` policy pull from GitHub |
| 4 | 192.168.88.13 | `q4-route2/` remote probe, defrag, audit |

Run everything in PowerShell **as Administrator**. Replace `OWNER/REPO` with this repository.

**Every laptop, once per window:** `Set-ExecutionPolicy -Scope Process Bypass -Force`

**Q2 (Member 2):** `cd q2-terraform; terraform init; terraform plan; terraform apply`

**Q3 (each client):**
```powershell
cd q3-route1
.\Install-PolicyAgent.ps1 -Repo OWNER/REPO
```
**Q4:** all laptops `.\q4-route2\Enable-LabRemoting.ps1`, then Member 4:
```powershell
cd q4-route2
.\Invoke-RemotePolicyProbe.ps1 -Repo OWNER/REPO -DefragMode Analyze
.\Invoke-RemotePolicyProbe.ps1 -Repo OWNER/REPO
```
**Peer check:** `.\verify\Verify-Lab.ps1 -Question 1` (or 2, 3, 4)

**After marking, every laptop:** `.\cleanup\Cleanup-Lab.ps1`

No passwords are stored in this repository.
