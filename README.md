# Lab 1: Active Directory & Hybrid Identity Lab

**Fictional company:** Sonder Energy Services (domain: `sonderenergy.internal`)

## Overview
A hands-on IAM (Identity and Access Management) lab built from scratch on Hyper-V. I deployed an Active Directory domain for a fictional energy company, automated the user lifecycle with PowerShell, hardened and audited the domain, and extended it to the cloud with Microsoft Entra ID hybrid sync. Every step was done manually first, then scripted, and documented below with screenshots.

## Environment
| Component | Details |
| --- | --- |
| DC01 | Windows Server 2025, domain controller, DNS, Entra Connect Sync (10.10.10.10) |
| WS01 | Windows 11 Enterprise, domain-joined workstation (10.10.10.20) |
| Network | Hyper-V internal switch with NAT (10.10.10.0/24) |
| Cloud | Microsoft Entra ID Free tenant, hybrid sync with password hash synchronization |

## What I built
- **Directory design:** 13-OU (Organizational Unit) structure and 7 RBAC (Role-Based Access Control) security groups
- **Provisioning automation:** PowerShell scripts for user creation, CSV-driven bulk onboarding with input validation, and safe reruns
- **User lifecycle (JML: Joiner, Mover, Leaver):** onboarding, role changes, and offboarding with an audit log
- **Least-privilege access:** department file shares with NTFS (New Technology File System) and share permissions, tested with a test account
- **Delegation:** help desk password resets without admin rights
- **Group Policy hardening:** password and lockout policy, workstation lock, and logon banner
- **Access reviews:** stale account report (30-day inactivity, 14-day grace period)
- **Auditing:** Advanced Audit Policy GPO (Group Policy Object) and a SACL (System Access Control List), with investigation of event IDs 4720, 4728, 4740, and 5136
- **Security assessment:** PingCastle scan and remediation (Privileged Accounts score 60 to 20)
- **Hybrid identity:** Entra Connect Sync with OU filtering, a least-privilege sync account with MFA (Multi-Factor Authentication), and a verified disable-in-AD test

## Scripts
| Script | Purpose |
| --- | --- |
| promote-dc01.ps1 | Promote DC01 to a domain controller |
| create-ous.ps1 | Build the OU structure |
| create-users.ps1 | Provision employees and managers |
| create-groups.ps1 | Create and populate RBAC groups |
| create-shares.ps1 | Create department shares with least-privilege permissions |
| joiner.ps1 / mover.ps1 / leaver.ps1 | JML lifecycle workflows |
| bulk-onboard.ps1 + new-hires.csv | CSV-driven bulk onboarding |
| offboard.ps1 | Reusable offboarding with an audit log |
| stale-accounts.ps1 | Stale account report exported to CSV |
| update-upn.ps1 | Switch users to a cloud-routable UPN suffix |

## Known findings and next steps
- Built-in Administrator is used daily. Next: create a named admin account and keep Administrator for emergencies.
- Remaining PingCastle findings: Anomalies (50) and Stale Objects (41).
- Lab 2 covers access management (SSO, Conditional Access, SCIM). Lab 3 covers governance and privileged access (PIM, access reviews, LAPS).

---

## Session 1: Hyper-V setup and Windows Server install

## Step 1: Readiness check
- **What I did:** Confirmed CPU virtualization is enabled; host is Windows 11 Pro.
- **Why it matters:** Hardware virtualization is required to run virtual machines.
- **Issues and how I fixed them:** Task Manager was blocked on my desktop by an administrator policy, so I moved the lab to my ThinkPad.

## Step 2: Hypervisor choice and downloads
- **What I did:** Chose Hyper-V over VirtualBox and enabled it. Downloaded Windows Server 2025 and Windows 11 Enterprise evaluation ISOs.
- **Why it matters:** Hyper-V is built into Windows 11 Pro, avoids conflicts with Windows security features, supports Windows 11's TPM requirement, and is used in enterprise environments.
- **Issues and how I fixed them:** First download was the Languages and Optional Features ISO, not the installer. Caught it by checking the file name and re-downloaded the SERVER_EVAL ISO.

## Step 3: Enabling Hyper-V (troubleshooting)
- **What I did:** Enabled Hyper-V, but the management console and Hyper-V service were missing even though Windows reported the feature as enabled. Verified with Get-WindowsOptionalFeature, Test-Path, and Get-Service, then disabled and re-enabled the feature with DISM to force a clean reinstall.
- **Why it matters:** Hyper-V is the hypervisor for the whole lab.
- **Issues and how I fixed them:** Feature state and actual install didn't match. Diagnosed it step by step instead of guessing, and DISM fixed it.

![Hyper-V Manager](Screenshots/01-hyperv-manager.png)

## Step 4: Created internal switch LabNet and NAT
- **What I did:** Created the internal switch LabNet and NAT on 10.10.10.0/24 with the host as gateway at 10.10.10.1, so lab VMs are isolated from my home network but still have internet.
- **Why it matters:** Mirrors how real companies keep domain controllers on an internal network, not exposed to the internet. NAT lets VMs get updates without outside access in.
- **Issues and how I fixed them:** None.

![LabNet network verified](Screenshots/02-labnet-network.png)

## Step 5: Created the DC01 Virtual Machine
- **What I did:** Created a Generation 2 VM named DC01 with 2 virtual processors, Dynamic Memory (2 GB startup, 4 GB max), a 60 GB dynamically expanding VHDX, and a connection to LabNet. Disabled automatic checkpoints.
- **Why it matters:** DC01 will be the domain controller, the server that stores all user accounts and handles every login. Generation 2 supports Secure Boot, which blocks untrusted software from loading at startup.
- **Issues and how I fixed them:** DC01 failed to start with "Unable to allocate 4096 MB of RAM." Task Manager showed only 1.7 GB free because 4.4 GB is reserved by integrated graphics and 9.9 GB was in use. Closed apps and lowered startup memory to 2 GB with a 4 GB dynamic maximum.

![DC01 VM settings](Screenshots/03-dc01-vm-settings.png)

## Step 6: Installed Windows Server 2025
- **What I did:** Installed Windows Server 2025 Standard Evaluation (Desktop Experience) and set the built-in Administrator password.
- **Why it matters:** Standard fits a domain controller since Datacenter features aren't needed. Desktop Experience provides graphical tools for learning; Server Core is a future stretch goal since it reduces attack surface and memory use.
- **Issues and how I fixed them:** Missed the "Press any key to boot from CD or DVD" prompt, so the VM attempted a PXE network boot. Clicked into the VM window to give it keyboard focus, reset it, and pressed a key immediately.

![Windows Server setup started](Screenshots/04-server-setup-started.png)

![Server Manager after first sign-in](Screenshots/05-server-manager.png)

## Step 7: First checkpoint
- **What I did:** Shut down DC01 cleanly and created a checkpoint named "Fresh install".
- **Why it matters:** Provides a known-good restore point before configuring Active Directory, so mistakes can be rolled back in seconds instead of reinstalling.
- **Issues and how I fixed them:** First clicked on Save instead of Shut Down, which put the VM in a saved (hibernated) state. Learned the difference between Save, Shut Down, and Turn Off, then resumed the VM and shut it down properly before taking the checkpoint.

![Fresh install checkpoint](Screenshots/06-checkpoint-fresh-install.png)

## Session 2: Creating Active Directory

## Step 8: Set up a static IP on DC01
- **What I did:** Assigned DC01 a static IP of 10.10.10.10/24 with gateway 10.10.10.1 and DNS pointing to itself. Verified with ipconfig.
- **Why it matters:** A domain controller needs a permanent address because every computer finds it by IP for logins and DNS. DNS points to itself because DC01 will become the DNS server for the domain.
- **Issues and how I fixed them:** Before the change, DC01 had a 169.254 APIPA address because LabNet has no DHCP server, which is why a static IP had to be set manually. After setting it, ping to the host gateway timed out because the host's Windows Firewall blocks inbound ICMP on the Public-profile LabNet adapter. Confirmed connectivity by pinging 1.1.1.1 successfully (0% loss).

![Static IP address for DC01](Screenshots/07-dc01-static-ip.png)

## Step 9: Renamed the server to DC01
- **What I did:** Renamed the server from its auto-generated name to DC01 and restarted. Verified with hostname.
- **Why it matters:** Follows a role-based naming convention so the server's purpose is clear. Done before promotion because a domain controller's name is recorded in Active Directory and DNS, making later renames complex.
- **Issues and how I fixed them:** After renaming, noticed DC01's clock was two hours behind because the time zone defaulted to Pacific during install. Fixed in Step 10.

![DC01 renamed](Screenshots/08-dc01-renamed.png)

## Step 10: Installed the AD DS role
- **What I did:** Set the time zone to Central, then installed the Active Directory Domain Services role and its management tools (Group Policy Management, Active Directory Administrative Center, AD DS snap-ins, and the Active Directory PowerShell module) through Server Manager.
- **Why it matters:** AD DS is the software that makes a server a domain controller. Installing the role adds the software only; promotion configures it.
- **Issues and how I fixed them:** Set the time zone to Central with Set-TimeZone before promotion, so event logs and timestamps match local time and the clock is correct ahead of Kerberos authentication.

![AD DS role selected](Screenshots/09-adds-role-selected.png)

![AD DS installed, configuration required](Screenshots/10-adds-installed.png)

## Step 11: Pre-promotion checkpoint
- **What I did:** Shut down DC01 and created a checkpoint named "AD DS installed, pre-promotion".
- **Why it matters:** Promotion is the largest and hardest-to-reverse change in the build. Taking a restore point before a major change mirrors standard change management practice.
- **Issues and how I fixed them:** After restarting, Server Manager briefly showed Roles: 0. Confirmed in Hyper-V Manager that the checkpoint tree was correct (no rollback), then refreshed Server Manager after it finished loading and confirmed Roles: 2 with AD DS listed.

![Pre-promotion checkpoint](Screenshots/11-checkpoint-pre-promotion.png)

## Step 12: Promoted DC01 to a domain controller
- **What I did:** Ran the AD DS Configuration Wizard to create a new forest with root domain sonderenergy.internal (NetBIOS: SONDERENERGY). Set forest and domain functional levels to Windows Server 2025, installed DNS, kept Global Catalog enabled, set a separate DSRM password, and kept default paths for NTDS and SYSVOL. Saved the generated PowerShell script as promote-dc01.ps1.
- **Why it matters:** Promotion creates the domain and turns DC01 into the authority for every login and DNS lookup. The DSRM password is a separate recovery account that works when Active Directory is offline. ntds.dit holds every password hash in the domain, making domain controllers high-value targets.
- **Issues and how I fixed them:** DNS delegation warning appeared because .internal has no public parent zone. Not needed since lab clients query DC01 directly.

![Deployment configuration](Screenshots/12-deployment-config.png)

![Domain controller options](Screenshots/13-dc-options.png)

![NetBIOS name](Screenshots/14-netbios-name.png)

![Paths](Screenshots/15-paths.png)

![Prerequisites check](Screenshots/16-prereq-check.png)

## Step 13: Verified the domain
- **What I did:** Signed in as SONDERENERGY\Administrator. Verified the domain with Get-ADDomain, confirmed the Server Manager shows the AD DS and DNS roles, and tested the DNS with nslookup for both the internal domain and an external site.
- **Why it matters:** Active Directory depends on DNS, so both had to be confirmed working. sonderenergy.internal resolving to 10.10.10.10 proves clients will be able to find the domain controller.
- **Issues and how I fixed them:** Server Manager showed Roles: 0 for several minutes after the first post-promotion boot while services started. First Get-ADDomain attempt failed from a typo (missing hyphen); recognized the "not recognized" error and corrected the typo.

![Domain sign-in screen](Screenshots/17-domain-sign-in.png)

![Get-ADDomain output](Screenshots/18-get-addomain.png)

![Server Manager roles](Screenshots/19-server-manager-roles.png)

![DNS tests](Screenshots/20-dns-tests.png)

## Step 14: Domain created checkpoint
- **What I did:** Shut down DC01 and created a checkpoint named "Domain created".
- **Why it matters:** Saves a clean, working domain controller before adding users, groups, and policies.
- **Issues and how I fixed them:** None.

![Domain created checkpoint](Screenshots/21-checkpoint-domain-created.png)

## Session 3: Organizing the company (OUs, Users, Groups)

## Step 15: Explored Active Directory Users and Computers
- **What I did:** Opened Active Directory Users and Computers (ADUC) and reviewed the default structure created by promotion: Builtin, Computers, Domain Controllers, ForeignSecurityPrincipals, Managed Service Accounts, and Users.
- **Why it matters:** Most default folders are containers, not OUs. Group Policy can't be linked to containers and delegation is limited, so a custom OU structure is needed. Domain Admins in the Users container is one of the most sensitive groups in the domain.
- **Issues and how I fixed them:** None.

![ADUC default view](Screenshots/22-aduc-default-view.png)

## Step 16: Designed the OU structure and created the top-level OU
- **What I did:** Designed the planned OU structure for Sonder Energy Services and created the top-level SonderEnergy OU manually in ADUC, with protection from accidental deletion enabled. The sub-OUs are created in Step 17.
- **Why it matters:** OUs, unlike default containers, support Group Policy and delegation. The structure is built around how objects will be managed: department-level policies, separate workstation and server policies, isolated service accounts for monitoring, and a DisabledUsers OU for offboarding.
- **Issues and how I fixed them:** None.

![Top-level OU](Screenshots/23-top-level-ou.png)

## Step 17: Scripted the OU structure with PowerShell ISE
- **What I did:** Automated OU creation by scripting create-ous.ps1 in PowerShell ISE in five commented sections, running each one separately with F8. Stored the base distinguished name in a $base variable, used New-ADOrganizationalUnit to create Users, Groups, Computers, ServiceAccounts, and DisabledUsers inside SonderEnergy, then used foreach loops to create department OUs (Engineering, Finance, HR, IT, Operations) under Users, and Workstations and Servers under Computers. Verified all 13 OUs with Get-ADOrganizationalUnit and in ADUC.
- **Why it matters:** Scripting repetitive work is faster, consistent, and repeatable. Running sections one at a time isolates errors, and comments make the script readable for others. Separate Workstations and Servers OUs allow different Group Policy for each.
- **Issues and how I fixed them:**
    - DC01 failed to start (0x8007000E, not enough memory) even with the same apps open as the previous session, since app memory use grows over time. Restarted the host and started DC01 before opening other apps.
    - Variables are cleared when PowerShell closes, so reran the $base line before continuing after a break.
    - A previous sitting ended with Section 2 only partly written and never run. Checked ADUC to confirm no OUs existed before running it, avoiding duplicates.
    - Renamed planned OUs to remove spaces (ServiceAccounts, DisabledUsers) for consistency and easier scripting.

![OU structure in ADUC](Screenshots/24-ou-structure-aduc.png)

![OU PowerShell verification](Screenshots/25-ou-powershell-output.png)

## Step 18: Created first employee account
- **What I did:** Created Maria Lopez (IT Support Specialist) by hand in the IT OU using ADUC, following a firstname.lastname naming convention (UPN: maria.lopez@sonderenergy.internal). Set a temporary password with "User must change password at next logon" and left "Password never expires" unchecked. Filled in Description, Office, E-mail, Job Title, Department, and Company attributes.
- **Why it matters:** A consistent naming convention keeps usernames predictable and readable in logs. Forcing a password change at first logon means only employees know their real password. Attributes like Department and Job Title drive real IAM processes such as dynamic groups, HR-driven provisioning, and audits. New accounts start with only Domain Users membership, following least privilege.
- **Issues and how I fixed them:** None.

![New user name page](Screenshots/26-new-user-name.png)

![Password options](Screenshots/27-new-user-password-options.png)

![Maria in the IT OU](Screenshots/28-maria-in-it-ou.png)

![Organization attributes](Screenshots/29-mari-organization-tab.png)

## Step 19: Automated account provisioning with PowerShell
- **What I did:** Automated account provisioning by scripting create-users.ps1 in PowerShell ISE in four sections. Section 1 stored the domain and Users OU in variables and prompted for a temporary password with Read-Host -AsSecureString. Section 2 created Daniel Kim (IT Manager) with New-ADUser and set him as Maria Lopez's manager with Set-ADUser. Section 3 created eight more employees across HR, Finance, Engineering, and Operations by looping through a data table of hashtables with one New-ADUser command. Section 4 linked each staff member to their department lead using a hashtable as a lookup table. Verified all 10 employees, their departments, titles, and managers with Get-ADUser, and confirmed direct reports in ADUC.
- **Why it matters:** Separating data (who to create) from logic (how to create them) makes onboarding repeatable: new hires only require new data, and shared settings are written once so they can't drift between accounts. No password is stored in the script. New-ADUser creates disabled accounts by default, so accounts are explicitly enabled. Manager attributes build the org structure, and Active Directory automatically maintains the matching direct reports.
- **Issues and how I fixed them:**
    - Mistyped a variable ($userOU) during a check. PowerShell returned nothing instead of an error, showing that misspelled variables fail silently.
    - Set-ADUser failed from a typo in the manager's username. Read the error, fixed it, and reran. The rerun showed New-ADUser "already exists" because the first run had partly succeeded. Learned to rerun only the failed line.
    - Found a typo in a Description value ("IT Manger") that PowerShell couldn't catch since text values are saved as typed. Corrected it with Set-ADUser and fixed the script.
    - Caught a parameter name typo (-UserPrincipleName) by reviewing the script before running. It would have failed all eight account creations.

![Section 1 variables and secure password prompt](Screenshots/30-create-users-section1.png)

![Daniel created and verified](Screenshots/31-daniel-created-verify.png)

![Daniel's direct reports](Screenshots/32-daniel-direct-reports.png)

![All employees verified](Screenshots/33-all-employees-verify.png)

![Managers verified](Screenshots/34-managers-verify.png)

![Aisha's direct reports](Screenshots/35-aisha-direct-reports.png)

## Step 20: Built role-based security groups
- **What I did:** Implemented role-based access control (RBAC) groups using a SG- naming convention. Created SG-IT by hand in ADUC (Global scope, Security type) and added members with Check Names. Scripted the rest in create-groups.ps1: department groups (SG-Engineering, SG-Finance, SG-HR, SG-Operations) were created with New-ADGroup and populated automatically by filtering users on their Department attribute. Created role groups SG-Managers, populated by finding users with direct reports, and SG-IT-HelpDesk, assigned by name. Verified all 7 groups and their members with Get-ADGroup and Get-ADGroupMember.
- **Why it matters:** Granting access to groups instead of individuals makes onboarding, offboarding, and access reviews manageable. Attribute-driven membership keeps groups accurate as people join or change roles. Privileged groups like the help desk are assigned deliberately, since powerful permissions should require approval rather than happen automatically.
- **Issues and how I fixed them:**
    - A typo in the Users OU distinguished name (DCinternal instead of DC=internal) was stored without error. Caught it by checking the variable's value before using it, preventing a confusing search failure in the next section.

![New group SG-IT](Screenshots/36-new-group-sg-it.png)

![SG-IT members](Screenshots/37-sg-it-members.png)

![create-groups.ps1 settings fixed](Screenshots/38-create-groups-section1.png)

![Department groups verified](Screenshots/39-department-groups-verify.png)

![Role groups verified](Screenshots/40-role-groups-verify.png)

## Step 21: Session 3 verification and checkpoint
- **What I did:** Confirmed Maria Lopez belongs to Domain Users, SG-IT, and SG-IT-HelpDesk, showing layered access by organization, department, and role. Copied all scripts to the project folder, shut down DC01, and created a "Session 3 complete" checkpoint.
- **Why it matters:** Users typically belong to several groups, each granting a different slice of access. The checkpoint preserves a fully organized domain before Group Policy changes.
- **Issues and how I fixed them:** None.

![Maria's group memberships](Screenshots/41-maria-member-of.png)

![Session 3 checkpoint](Screenshots/42-checkpoint-session3.png)

## Session 4: Domain-joined Windows 11 Workstation

## Step 22: Planned memory for two VMs
- **What I did:** Checked available host memory before building a second VM and planned around the 4 GB Windows 11 installer requirement.
- **Why it matters:** Running two VMs on 16 GB (4.4 GB reserved by integrated graphics) requires deliberate resource planning.
- **Issues and how I fixed them:** See Step 23.

## Step 23: Created and installed WS01 workstation
- **What I did:** Created a Generation 2 VM named WS01 with 2 virtual processors, a 64 GB dynamically expanding disk, TPM and Secure Boot enabled, and a connection to LabNet. Installed Windows 11 Enterprise Evaluation with a separate local admin account, then lowered memory to 2 GB startup (1 GB minimum, 3 GB maximum) after installation.
- **Why it matters:** WS01 represents an employee's computer. Windows 11 requires TPM 2.0, Secure Boot, 2 processors, 4 GB RAM to install, and a 64 GB disk, reflecting modern endpoint security baselines. Enterprise edition supports domain join; Windows 11 Home does not.
- **Issues and how I fixed them:** 
    - Only 2.4 GB was available with DC01 running, below the installer's 4 GB requirement. Hyper-V VM memory doesn't appear in Task Manager's process list. Installed WS01 with DC01 shut down, capped DC01's maximum memory at 3 GB, then reduced WS01 to 2 GB startup after installation.
    - Clicked Finish before capturing the wizard summary; used the VM Settings page instead.

![WS01 settings](Screenshots/43-ws01-settings.png)

![WS01 setup started](Screenshots/44-ws01-setup-started.png)

![WS01 desktop](Screenshots/45-ws01-desktop.png)

![Both VMs running](Screenshots/46-both-vms-running.png)

## Step 24: Configured WS01 networking with PowerShell
- **What I did:** Assigned WS01 a static IP of 10.10.10.20/24 with a gateway 10.10.10.1 and DNS pointing to DC01 (10.10.10.10) using New-NetIPAddress and Set-DnsClientServerAddress. Verified with ipconfig /all and nslookup.
- **Why it matters:** Domain join depends on DNS. Clients find the domain controller by querying DNS, so a workstation must use the DC as its DNS server. Misconfigured DNS is one of the most common causes of failed domain joins.
- **Issues and how I fixed them:** nslookup showed "DNS request timed out" and "Server: UnKnown" before returning the correct answer. This is a failed reverse lookup, because DC01 has no reverse lookup zone; forward lookups worked.

![WS01 network config](Screenshots/47-ws01-network-config.png)

## Step 25: Activated Windows
- **What I did:** Investigated a "Windows License is expired" watermark. Confirmed internet access, checked license details with slmgr /dlv and activated online with slmgr /ato.
- **Why it matters:** An unactivated evaluation can restrict use. Diagnosing the cause avoided an unnecessary reinstall.
- **Issues and how I fixed them:** The warning appeared because WS01 had no network during setup and couldn't activate. Activation succeeded once networking was configured, and the license now shows valid for 90 days.

![WS01 activated](Screenshots/48-ws01-activated.png)

## Step 26: Joined WS01 to the domain
- **What I did:** Renamed the computer and joined it to sonderenergy.internal in one command with Add-Computer, using domain admin credentials. Signed in as maria.lopez, completed the forced password change, and verified the domain login and group memberships (SG-IT, SG-IT-HelpDesk) with whoami and whoami /groups.
- **Why it matters:** Domain join creates a computer account in Active Directory, lets employees sign in with domain credentials checked by the DC, and enables Group Policy. Group memberships travel with the user's login and drive access to resources.
- **Issues and how I fixed them:** Maria's sign-in was blocked with a Remote Desktop rights error because Hyper-V Enhanced Session connects over RDP, and standard users aren't in the Remote Desktop Users group by default. Switched to a basic session instead of granting unneeded remote access, following least privilege.

![Domain sign-in](Screenshots/49-ws01-domain-sign-in.png)

![Maria desktop](Screenshots/50-maria-desktop.png)

![whoami as Maria](Screenshots/51-maria-whoami.png)

## Step 27: Moved WS01 into the Workstations OU
- **What I did:** Moved the WS01 computer account from the default Computers container to SonderEnergy/Computers/Workstations in ADUC.
- **Why it matters:** New computers land in the default Computers container, which can't receive Group Policy. Placing WS01 in the Workstations OU lets workstation policies apply to it.
- **Issues and how I fixed them:** None.

![WS01 in Workstations OU](Screenshots/52-ws01-in-workstations-ou.png)

## Step 28: Session 4 checkpoints
- **What I did:** Shut down WS01 first, then DC01,
  and created "Session 4 complete" checkpoints on
  both VMs.
- **Why it matters:** Shutting down workstations
  before the domain controller they depend on
  mirrors planned maintenance order. Checkpoints
  save a working domain-joined environment before
  Group Policy changes in Session 5.
- **Issues and how I fixed them:** None.

![Session 4 checkpoints](Screenshots/53-checkpoints-session4.png)

## Session 5: Group Policy

## Step 29: Reviewed the Default Domain Policy
- **What I did:** Opened the Group Policy Management Console (GPMC) and reviewed the Default Domain Policy's password and lockout settings.
- **Why it matters:** The default lockout threshold was 0, meaning accounts never lock and password guessing is unlimited. Minimum length was only 7.
- **Issues and how I fixed them:**
    - WS01 failed to start from low host memory. Disabled unneeded startup apps, restarted the host, and started DC01 before WS01.
    - The GPMC Settings report was blocked by IE Enhanced Security Configuration. Allowed only the local about:security_mmc.exe page, keeping web browsing blocked on the DC.

![Default Domain Policy](Screenshots/54-gpmc-default-policy.png)

## Step 30: Hardened password and lockout policy
- **What I did:** Edited the Default Domain Policy: minimum password length 14, maximum password age 365 days, account lockout threshold 10, lockout duration 15 minutes, and counter reset after 15 minutes.
- **Why it matters:** Length is the strongest defense against password cracking. Lockout stops brute force guessing. Following NIST SP 800-63B, avoided frequent forced changes that lead to predictable passwords. Domain password policy only applies from a GPO linked at the domain level.
- **Issues and how I fixed them:** None.

![Password policy](Screenshots/55-password-policy.png)

![Lockout policy](Screenshots/56-lockout-policy.png)

## Step 31: Created a workstation security GPO
- **What I did:** Created and linked SE-Workstation-Security to the Workstations OU, using a naming convention (company prefix, target, purpose). Configured a 15-minute inactivity lock, hid the last signed-in user, and added a legal logon banner.
- **Why it matters:** Linking at the OU level targets only workstations, not servers. These settings reduce risk from unattended computers, avoid exposing valid usernames, and meet common compliance expectations for logon banners.
- **Issues and how I fixed them:** None.

![Workstation GPO settings](Screenshots/57-workstation-gpo-settings.png)

## Step 32: Applied and verified Group Policy
- **What I did:** Restarted WS01, confirmed the logon banner and hidden username, then verified applied GPOs with gpresult /scope computer /r. Both SE-Workstation-Security and Default Domain Policy applied.
- **Why it matters:** gpresult is the first tool for troubleshooting policies that don't seem to apply. It shows which GPOs applied and why.
- **Issues and how I fixed them:**
    - Policies didn't appear after the first
      restart because of Fast Logon Optimization,
      which applies policy in the background.
      A second restart applied them.
    - Elevated on WS01 with the Domain Admin
      account, which leaves privileged credentials
      on a workstation where they could be stolen.
      Restarted WS01 to clear them and used the
      local admin account afterward, following
      tiered administration.

![Logon banner](Screenshots/58-ws01-logon-banner.png)

![gpresult output](Screenshots/59-ws01-gpresult.png)

## Step 33: Tested account lockout and unlock
- **What I did:** Entered 10 wrong passwords for maria.lopez on WS01 to trigger lockout, found the locked account with Search-ADAccount -LockedOut, unlocked it with Unlock-ADAccount, and confirmed she could sign in again.
- **Why it matters:** Proves the lockout policy stops brute force attempts domain-wide. Finding and unlocking accounts is a common help desk task, and should follow identity verification to prevent social engineering.
- **Issues and how I fixed them:** None.

![Login delay](Screenshots/60-login-delay.png)

![Maria locked out](Screenshots/61-maria-locked-out.png)

![Unlock Maria](Screenshots/62-unlock-maria.png)

## Step 34: Session 5 checkpoints
- **What I did:** Shut down WS01, then DC01, and created "Session 5 complete" checkpoints on both VMs.
- **Why it matters:** Saves a working environment with hardened domain policies before the joiner, mover, leaver work in Session 6.
- **Issues and how I fixed them:** None.

![Session 5 checkpoints](Screenshots/63-checkpoints-session5.png)

## Session 6: Joiner, mover, leaver lifecycle

## Step 35: Onboarded a new hire (joiner)
- **What I did:** Scripted onboarding in joiner.ps1: created Sofia Martinez (Finance, Accounts Payable Specialist) with New-ADUser, set her manager at creation, kept the account disabled until her start date, added her to SG-Finance, then enabled the account with Enable-ADAccount. Verified with Get-ADUser.
- **Why it matters:** Pre-staging accounts as disabled avoids active, unmonitored accounts before start dates. Access comes from the role-based group, not copied from a coworker, which follows least privilege. The temporary password had to meet the 14-character policy from Session 5.
- **Issues and how I fixed them:** None.

![Joiner verified](Screenshots/64-joiner-sofia.png)

## Step 36: Created department file shares
- **What I did:** Scripted create-shares.ps1 to create five department shares (Engineering, Finance, HR, IT, Operations). Removed inherited NTFS permissions with icacls and granted only Domain Admins, SYSTEM, and the matching department group (Modify). Shared each folder with New-SmbShare, limited to admins and the department group. Reviewed the result in the Security tab and Effective Access.
- **Why it matters:** Security groups grant nothing until they're tied to resources. Restricting both share and NTFS permissions to role-based groups means access follows group membership (RBAC), and employees get Modify, not Full control, so they can't grant access to others (least privilege). In production, shares would live on a dedicated file server, not a DC.
- **Issues and how I fixed them:** Realized the department groups weren't granting access to anything yet. Added file shares so group membership controls real resources.

![File shares](Screenshots/65-file-shares.png)

![Effective access](Screenshots/65b-finance-effective-access.png)

## Step 37: Tested group-based access
- **What I did:** Signed into WS01 as marcus.reed (forced password change, with the 14-character policy enforced). Opened \\DC01\Finance successfully as a member of SG-Finance, and was denied at \\DC01\HR.
- **Why it matters:** Proves security groups control real access: same user, same server, different result based only on group membership.
- **Issues and how I fixed them:** None.

![Marcus Finance access granted](Screenshots/66-marcus-finance-access.png)

![Marcus HR denied](Screenshots/67-marcus-hr-denied.png)

## Step 38: Built the Managers share manually
- **What I did:** Created C:\Shares\Managers, removed inherited NTFS permissions, granted Domain Admins and SYSTEM Full Control and SG-Manager Modify. Shared it as \\DC01\Managers with Everyone removed, Domain Admins Full, SG-Managers Change.
- **Why it matters:** Manually rebuilt what create-shares.ps1 automates. Least privilege on both layers (defense in depth); Modify, not Full Control, so users can't change permissions.
- **Issues and how I fixed them:**
    - Found an unexpected BUILTIN\Administrators (This folder only) entry. icacls showed the script-built Finance share had the same entry, so it is consistent Windows behavior. Kept for consistency.
    - Share was first created on the parent folder (C:\Shares), exposing all department folder names. Found it with Get-SmbShare, removed it, and re-shared the correct folder.

![Managers inherited permissions](Screenshots/68-managers-inherited-permissions.png)

![Managers NTFS permissions](Screenshots/69-managers-ntfs-permissions.png)

![Managers share permissions](Screenshots/70-managers-share-permissions.png)

## Step 39: Mover (Marcus Reed to Operations)
- **What I did:** Recorded his groups, updated title, description, department, and manager (Jordan Hayes), added to SG-Operations , removed SG-Finance, moved him to the Operations OU. Verified with Get-ADUser. Saved the same process as mover.ps1.
- **Why it matters:** Removing old access prevent privilege creep. OUs organize accounts; groups grant access.
- **Issues and how I fixed them:** None.

![Marcus groups before](Screenshots/71-marcus-member-of-before.png)

![Marcus groups after](Screenshots/72-marcus-member-of-after.png)

![Marcus organization after](Screenshots/73-marcus-organization-after.png)

![Marcus in Operations OU](Screenshots/74-marcus-operations-ou.png)

![Marcus mover verified](Screenshots/75-marcus-mover-verified.png)

## Step 40: Leaver (Carlos Rivera Offboarded)
- **What I did:** Recorded his groups, disabled the account, set a dated description, removed all groups, and moved him to DisabledUsers. Verified with Get-ADUser. Saved the process as leaver.ps1.
- **Why it matters:** Disabling (not deleting) keeps the SID, logs, and data for investigations or rehire. Removing groups means an accidental re-enable grants no access.
- **Issues and how I fixed them:** None.

![Carlos groups before](Screenshots/76-carlos-member-of-before.png)

![Carlos disabled](Screenshots/77-carlos-disabled.png)

![Carlos in DisabledUsers](Screenshots/78-carlos-disabled-users.png)

![Carlos leaver verified](Screenshots/79-carlos-leaver-verified.png)

## Step 41: Delegated password resets to help desk
- **What I did:** Used the Delegation of Control Wizard on the Users OU to give SG-IT-HelpDesk the right to reset passwords and force a change at next logon.
- **Why it matters:** Least Privilege: help desk can reset employee passwords without Domain Admin rights. Scoped to the UsersOU, so admin and service accounts are excluded.
- **Issues and how I fixed them:** None.

![Help desk delegation](Screenshots/80-helpdesk-delegation.png)

## Step 42: Tested Marcus's access after the move
- **What I did:** Signed into WS01 as marcus.reed. \\DC01\Operations opened and \\DC01\Finance was denied.
- **Why it matters:** Same user, same server, opposite result from Step 37. Access followed group membership (RBAC). A fresh sign-in issues a new Kerberos ticket, so the change applied immediately.
- **Issues and how I fixed them:** None.

![Marcus Operations access](Screenshots/81-marcus-operations-access.png)

![Marcus Finance denied](Screenshots/82-marcus-finance-denied.png)

## Step 43: Tested help desk delegation
- **What I did:** Confirmed maria.lopez is in SG-IT-HelpDesk. Checked Effective Access on Sofia's account (Reset password allowed). Ran Set-ADAccountPassword with Maria's credentials: reset Sofia succeeded, reset Administrator was denied.
- **Why it matters:** Proves least privilege both ways: help desk can reset employee passwords but cannot take over admin accounts.
- **Issues and how I fixed them:** 
    - net user/domain returned Access denied even though Effective Access showed Reset password allowed. Used Set-ADAccountPassword instead.
    - First Administrator tests failed at authentication (mistyped credentials, badPwdCount 2), not authorization. Proved Maria's credentials with a read-only Get-ADUser, then reran for a true Access denied result.

![Maria effective access on Sofia](Screenshots/83-maria-effective-access-sofia.png)

![Help desk reset success](Screenshots/84-helpdesk-reset-success.png)

![Help desk reset admin denied](Screenshots/85-helpdesk-reset-admin-denied.png)

## Session 7: PowerShell automation

## Step 44: Bulk onboarding from a CSV
- **What I did:** Listed managers with Get-ADUser, built new-hires.csv (4 hires), onboarded one by hand in ADUC (about 2-3 minutes), then wrote bulk-onboard.ps1 to read the CSV, check each row (account exists? manager valid?), and create the rest with title, department, manager, OU, and group.
- **Why it matters:** Bulk provisioning automation with input validation. The script skips existing accounts and flags invalid managers, so it is safe to rerun (idempotent).
- **Issues and how I fixed them:**
  - Import-Csv failed because the file was saved as new-hires.csv.txt (extensions hidden). Turned on file name extensions and renamed it.
  - Found that Engineering has no manager, so new hires were kept in departments with managers.
  - Known limitation: one shared temporary password; production would use unique random passwords.

![Managers list](Screenshots/86-managers-list.png)

![New hires CSV](Screenshots/87-new-hires-csv.png)

![Olivia manual onboarding](Screenshots/88-olivia-manual-organization.png)

![Import-Csv preview](Screenshots/89-import-csv-preview.png)

![Pre-flight check](Screenshots/90-preflight-check.png)

![Bulk onboard results](Screenshots/92-bulk-onboard-results.png)

![Bulk onboard verified](Screenshots/93-bulk-onboard-verified.png)

![Rerun skips all](Screenshots/94-bulk-onboard-rerun-skips.png)

## Step 45: Reusable offboarding script
- **What I did:** Turned leaver.ps1 into offboard.ps1, which takes the user as a parameter (-User). It checks the account exists, logs the user's groups to offboard-log.txt, disables the account, sets a dated description, removes all groups, and moves it to DisabledUsers. Tested with a fake name (stopped with an error, nothing changed) and offboarded noah.bennett.
- **Why it matters:** One script offboards any user consistently. Input validation prevents mistakes, and the log creates an audit trail of removed access (recorded before removal).
- **Issues and how I fixed them:** The first test printed nothing because the script was not saved yet. Saved with Ctrl + S and reran.

![Offboard script tests](Screenshots/95-offboard-script-tests.png)

![Offboard audit log](Screenshots/96-offboard-log.png)

## Step 46: Stale account report
- **What I did:** Checked lastLogon vs. lastLogonTimestamp by hand in the Attribute Editor (they differed by about 13 minutes; lastLogonTimestamp replicates but can lag up to about 14 days). Wrote stale-accounts.ps1 to find enabled employee accounts with no sign-in in 30 days or never, skipping accounts newer than 14 days, and export the results to CSV. Found 8 accounts that were created and never used.
- **Why it matters:** Stale accounts are a common attack path. The report supports access reviews: send it to managers to confirm, then offboard confirmed accounts with offboard.ps1.
- **Issues and how I fixed them:** None. Added a 14-day grace period so brand-new accounts are not false positives.

![Maria last logon attributes](Screenshots/97-maria-lastlogon.png)

![Stale accounts report](Screenshots/98-stale-accounts-report.png)

![Stale accounts CSV export](Screenshots/99-stale-accounts-csv.png)

## Session 8: Auditing and security assessment

## Step 47: Enabled audit logging with Group Policy
- **What I did:** Checked the default audit policy with auditpol. Server 2025 logged successful account and group changes, but not failed attempts, and Directory Service Changes was off. Created a DC Audit Policy GPO linked to the Domain Controllers OU, set six Advanced Audit Policy subcategories to Success and Failure (Credential Validation, User Account Management, Security Group Management, Directory Service Changes, Logon, Account Lockout), applied it with gpupdate /force, and verified with auditpol.
- **Why it matters:** Audit logs are the evidence trail for investigations. Failure auditing records blocked attempts, which are often early warning signs of probing or privilege escalation. A dedicated GPO keeps the change documented and easy to roll back.
- **Issues and how I fixed them:** None.

![Audit policy before](Screenshots/100-auditpol-before.png)

![Audit policy GPO](Screenshots/101-audit-policy-gpo.png)

![Audit policy after](Screenshots/102-auditpol-after.png)

## Step 48: Generated and investigated audit events
- **What I did:** Created a test user (audit.test), added it to SG-HR, and changed its title, then found each event in Event Viewer: 4720 (user created), 4728 (added to group). No 5136 appeared for the title change, so I added an auditing entry (SACL) on the Users OU for Everyone, Write all properties, on Descendant User objects. After that, 5136 recorded the attribute, old value, and new value. Triggered a lockout with 11 bad passwords (4740) and pulled a full timeline with Get-WinEvent. Offboarded the test account with offboard.ps1.
- **Why it matters:** Each event shows who, what, and when, which is the evidence trail for investigations. Directory Service Changes auditing needs both the GPO and a SACL on the objects. Key IAM event IDs: 4720, 4728, 4740, 5136.
- **Issues and how I fixed them:**
  - No 5136 for the title change: the GPO alone was not enough. Added a SACL on the Users OU.
  - First SACL entry applied to "Descendant account objects" instead of "Descendant User objects." Edited it to User objects.

![Event 4720 user created](Screenshots/103-event-4720-user-created.png)

![Event 4728 group add](Screenshots/104-event-4728-group-add.png)

![Users OU auditing entry](Screenshots/105-users-ou-sacl.png)

![Event 5136 title change](Screenshots/106-event-5136-title-change.png)

![Get-WinEvent timeline](Screenshots/107-get-winevent-results.png)

## Step 49: PingCastle AD security assessment
- **What I did:** Downloaded PingCastle Community Edition 4.1.2.0 from the official Netwrix source and verified its digital signature (Netwrix Corporation, Sectigo countersigned). Ran a privileged healthcheck on sonderenergy.internal: Domain Risk 60/100, driven by Privileged Accounts (60). Fixed four findings: enabled the AD Recycle Bin, set "Account is sensitive and cannot be delegated" on Administrator, emptied Schema Admins, and protected the Domain Controllers OU from accidental deletion. Rescanned: Privileged Accounts 60 to 20, Domain Risk 60 to 50 (Anomalies is now the highest category).
- **Why it matters:** PingCastle maps AD misconfigurations to a risk score with fix guidance. Remediation was prioritized by score impact, then verified with a rescan.
- **Known findings (not fixed yet):**
  - Built-in Administrator used daily. Fix: create a named admin account and reserve Administrator for emergencies.
  - Anomalies (50): Backup, Pass-the-credential, and Audit findings.
  - Stale Objects (41): old authentication protocols.
- **Issues and how I fixed them:**
  - Netwrix rejected a personal Gmail address for the download. Used my university email.
  - In a real environment, I would run PingCastle from an admin workstation, not a domain controller. Reports are kept private because they map the domain's weaknesses.

![PingCastle signature](Screenshots/108-pingcastle-signature.png)

![PingCastle scan complete](Screenshots/109-pingcastle-scan-complete.png)

![PingCastle scores before](Screenshots/110-pingcastle-scores.png)

![Privileged account findings](Screenshots/111-pingcastle-privileged-findings.png)

![Recycle Bin enabled](Screenshots/112-recycle-bin-enabled.png)

![Administrator sensitive flag](Screenshots/113-admin-sensitive-flag.png)

![Schema Admins empty](Screenshots/114-schema-admins-empty.png)

![Domain Controllers OU protected](Screenshots/115-dc-ou-protected.png)

![PingCastle scores after fixes](Screenshots/116-pingcastle-after-fixes.png)

## Session 9: Hybrid identity with Entra ID

## Step 50: Entra ID tenant and UPN suffix prep for hybrid sync
- **What I did:** Fully patched DC01 before installing sync tooling. Created a free Azure account with an Entra ID Free tenant (primary domain nathanhuynh04gmail.onmicrosoft.com). Created a dedicated syncadmin cloud account with the Hybrid Identity Administrator role. Added nathanhuynh04gmail.onmicrosoft.com as an alternative UPN suffix in AD Domains and Trusts. Changed Maria Lopez's UPN by hand, then wrote update-upn.ps1 to update every user in the SonderEnergy Users OU (12 updated, 1 skipped because it was already done) and verified all 13 with Get-ADUser.
- **Why it matters:** .internal is a reserved, non-routable domain that can't be verified in Entra. Without a routable suffix, synced users would get a different cloud sign-in name than their AD name. The sync account uses least privilege (Hybrid Identity Administrator, not Global Administrator). The script is safe to rerun, and the pre-Windows 2000 logon (SONDERENERGY\username) is unchanged, so on-prem sign-in is not affected.
- **Issues and how I fixed them:**
  - First UPN suffix entry had a typo (on.microsoft.com). Removed it and re-added the correct suffix.
  - Tenant rename to "Sonder Energy Services" did not show right away. It applied on its own later (propagation delay, no fix needed).  
  - DC01 showed a black screen after the update restart. The VM was running fine; reconnected the Hyper-V viewer and signed in.

![DC01 up to date](Screenshots/117-dc01-up-to-date.png)

![Entra tenant overview](Screenshots/118-entra-overview.png)

![Sync admin role](Screenshots/119-syncadmin-role.png)

![UPN suffix added](Screenshots/120-upn-suffix-added.png)

![UPN changed manually](Screenshots/121-upn-changed-manual.png)

![Bulk UPN update](Screenshots/122-upn-bulk-update.png)

![UPN verification](Screenshots/123-upn-verify.png)

## Step 51: Installed Microsoft Entra Connect Sync
- **What I did:** Signed in as syncadmin and registered Microsoft Authenticator for MFA (Multi-Factor Authentication). Downloaded Entra Connect Sync from the Entra admin center (its only official source now) and verified the digital signature (Microsoft Corporation). Ran a custom install instead of Express: password hash synchronization, syncadmin for the Entra connection, and a new limited AD connector account created with Administrator credentials that were used once and not stored. Limited sync to the SonderEnergy Users and Groups OUs. The first sync brought 13 users into Entra with on-premises sync enabled, UPNs matching AD exactly, and group memberships included.
- **Why it matters:** Users now have one identity for on-prem and cloud. OU filtering keeps the built-in Administrator, service accounts, and disabled users out of the cloud (least privilege, smaller attack surface). The export deletion threshold (500) stops a sync from mass-deleting cloud accounts by mistake, and the mS-DS-ConsistencyGuid source anchor permanently links each AD user to its cloud account.
- **Issues and how I fixed them:**
  - The wizard listed the onmicrosoft suffix as "Not Added." Continued with the override box checked, then confirmed after the first sync that UPNs matched AD (the label was cosmetic).
  - Chose "No, this app only" at sign-in so the domain controller was not registered as a device in Entra.
  - The wizard recommends a TPM (Trusted Platform Module) on the sync server. Noted it but did not configure it in the lab VM.

![Connect Sync not installed](Screenshots/124-connect-sync-not-installed.png)

![Installer signature verified](Screenshots/125-entra-connect-signature.png)

![AD directory connected](Screenshots/126-connect-directories.png)

![Entra sign-in configuration](Screenshots/127-entra-signin-config.png)

![OU filtering](Screenshots/128-ou-filtering.png)

![Ready to configure](Screenshots/129-ready-to-configure.png)

![Configuration complete](Screenshots/130-configuration-complete.png)

![Synced users in Entra](Screenshots/131-synced-users.png)

![Maria synced profile](Screenshots/132-maria-synced-profile.png)

## Step 52: Disable-in-AD test
- **What I did:** Disabled Ryan Brooks in AD. Checked the sync schedule with Get-ADSyncScheduler (automatic delta sync every 30 minutes), then forced a delta sync with Start-ADSyncSyncCycle. Ryan's Entra account showed Disabled within about a minute. Re-enabled him and synced again to restore the lab.
- **Why it matters:** Offboarding in AD now carries to the cloud automatically. Without sync, a disabled AD user could still reach email and cloud apps from anywhere. Disabling only blocks new sign-ins, so a real offboarding should also revoke sessions to end existing ones.
- **Issues and how I fixed them:** None.

![Ryan disabled in AD](Screenshots/133-ryan-disabled-ad.png)

![Forced delta sync](Screenshots/134-force-delta-sync.png)

![Ryan disabled in Entra](Screenshots/135-ryan-disabled-entra.png)