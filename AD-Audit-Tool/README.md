# PowerShell Active Directory Security & Account Audit Tool

A read-only PowerShell utility for reviewing Active Directory user accounts and producing CSV and HTML reports.

## What it checks

- Enabled accounts with an old or missing recorded logon timestamp
- Locked accounts
- Expired passwords and passwords expiring soon
- Membership in recognized privileged groups, including nested membership
- Disabled accounts that still have direct group memberships
- Accounts with a missing Department value
- AdminCount = 1 as a review indicator; this value can remain after access changes and does not prove current privileged membership

The script does not unlock, disable, modify, or delete accounts. It only reads directory data and writes reports to the local output folder.

## Requirements

- Windows PowerShell 5.1 on Windows (recommended); PowerShell 7 may work if the Active Directory module imports successfully
- Active Directory PowerShell module, available through RSAT or on a domain controller
- Read access to the user and group properties being queried
- Run it only in an AD environment you are authorized to audit; a lab domain is recommended for practice

## Run

Open PowerShell in the folder containing the script and run:

    ./AD-Audit-Tool.ps1

The default review thresholds are 90 days for inactivity and 14 days for password expiry. Reports are written under Reports/ with timestamped filenames.

You can change the thresholds or restrict the scan to an OU:

    ./AD-Audit-Tool.ps1 -InactiveDays 60 -PasswordExpiryDays 10
    ./AD-Audit-Tool.ps1 -SearchBase 'OU=Users,DC=example,DC=test' -OutputDirectory './Reports'

To query a specific domain controller, pass -Server with its DNS name. The script uses the current PowerShell identity and does not ask for or store credentials.

## Reports and privacy

The CSV contains one row per user. The HTML report contains a summary and accounts with findings. Account names, departments, group memberships, and logon dates can be sensitive. Keep generated reports local and review them before sharing any screenshot. The included examples use fictional data only.

MemberOf reports direct group memberships; the primary group is not included by that AD attribute. Privileged group checks expand nested membership for the recognized groups listed in the script. The checks are starting points for review, not a replacement for a full access review.

## Türkçe

Bu araç, Active Directory kullanıcı hesaplarını salt okunur şekilde inceler ve CSV ile HTML raporu üretir. Hesapların kilidini açmaz, devre dışı bırakmaz, değiştirmez veya silmez. Varsayılan olarak 90 gündür giriş yapmayan etkin hesapları ve 14 gün içinde parolası dolacak hesapları işaretler; kilitli hesapları, belirli ayrıcalıklı grup üyeliklerini, devre dışı hesapların doğrudan grup üyeliklerini ve bölüm bilgisi eksik kayıtları da raporlar.

Windows üzerinde PowerShell 5.1 veya PowerShell 7, Active Directory modülü ve gerekli okuma izinleri gerekir. Önce yetkili olduğunuz bir test/lab ortamında kullanın. Oluşturulan raporlar gerçek hesap bilgileri içerebilir; GitHub'a yüklemeyin. Examples/ altındaki örnekler tamamen kurgusaldır.

## Project repository

This project is part of burakk84/powershell-scripts: https://github.com/burakk84/powershell-scripts
