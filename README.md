# LEMP Stack Terraform — Windows Deployment Guide

> **Stack:** Ubuntu 24.04 LTS · Nginx · PHP 8.3 · MySQL 8.0 (RDS) · EC2 + RDS on t3.large

---

## Prerequisites

- Windows 10 or Windows 11
- PowerShell (run as Administrator for install steps)
- AWS account with an IAM user that has EC2 and RDS permissions
- An existing EC2 Key Pair created in the AWS Console

---

## Step 1 — Install Terraform

### Option A: Winget (Recommended)
```powershell
winget install HashiCorp.Terraform
```

### Option B: Chocolatey
```powershell
# Install Chocolatey first (PowerShell as Administrator)
Set-ExecutionPolicy Bypass -Scope Process -Force
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
iex ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))

# Then install Terraform
choco install terraform -y
```

### Option C: Manual
1. Download **Windows AMD64** zip from https://developer.hashicorp.com/terraform/downloads
2. Extract `terraform.exe` to `C:\terraform\`
3. Add to PATH:
```powershell
[Environment]::SetEnvironmentVariable("Path", $env:Path + ";C:\terraform", "Machine")
```

### Verify Installation
```powershell
terraform -version
```

---

## Step 2 — Install & Configure AWS CLI

```powershell
winget install Amazon.AWSCLI
```

Verify:
```powershell
aws --version
```

Configure credentials:
```powershell
aws configure
```

Enter the following when prompted:
```
AWS Access Key ID:     → paste your key
AWS Secret Access Key: → paste your secret
Default region name:   → us-east-1
Default output format: → json
```

> Credentials are saved automatically to `C:\Users\<YourUser>\.aws\credentials`

---

## Step 3 — Edit main.tf

Open `main.tf` in any editor (VS Code, Notepad) and replace these two values:

```hcl
key_name = "your-key-pair-name"   # your EC2 key pair name from AWS Console
password = "ChangeMe_Str0ng!"     # set a strong password
```

---

## Step 4 — Navigate to Your Project Folder

```powershell
cd C:\Users\YourName\Desktop\terraform-lemp
```

---

## Step 5 — Initialise Terraform

```powershell
terraform init
```

Expected output:
```
Terraform has been successfully initialized!
```

---

## Step 6 — Preview the Plan

```powershell
terraform plan
```

Review the output — you should see **6 resources to add**. No changes are made at this step.

---

## Step 7 — Deploy

```powershell
terraform apply
```

Type `yes` and press Enter when prompted.

> ⏳ Wait **5–10 minutes** — RDS takes longer than EC2 to provision.

---

## Step 8 — Get Your IPs and Endpoints

```powershell
terraform output
```

Sample output:
```
ami_used              = "ami-0xxxxxxxxxxxxxxxxx"
rds_endpoint          = "lemp-mysql.xxxx.us-east-1.rds.amazonaws.com:3306"
rds_port              = 3306
web_server_public_dns = "ec2-x-x-x-x.compute-1.amazonaws.com"
web_server_public_ip  = "54.x.x.x"
```

Visit `http://<web_server_public_ip>` in your browser — you should see the PHP info page confirming Nginx + PHP 8.3 are running.

---

## Step 9 — SSH into EC2 from Windows

Windows 10/11 has a built-in OpenSSH client:

```powershell
ssh -i C:\Users\YourName\.ssh\your-key-pair.pem ubuntu@<web_server_public_ip>
```

### Fix .pem File Permission Error

If you get a permissions error on the `.pem` file, run:

```powershell
icacls "C:\Users\YourName\.ssh\your-key-pair.pem" /inheritance:r /grant:r "$($env:USERNAME):(R)"
```

---

## Step 10 — Connect PHP App to RDS

Use the `rds_endpoint` output as your database host in your app config:

```
DB_HOST = lemp-mysql.xxxx.us-east-1.rds.amazonaws.com
DB_PORT = 3306
DB_NAME = lemp_db
DB_USER = lemp_admin
DB_PASS = ChangeMe_Str0ng!
```

> Remove the `:3306` suffix from the endpoint if your framework handles the port separately.

---

## Step 11 — Destroy Everything When Done

```powershell
terraform destroy
```

Type `yes` to confirm. This deletes all AWS resources and stops all billing.

---

## Quick Reference — All Commands in Order

```powershell
winget install HashiCorp.Terraform
winget install Amazon.AWSCLI
aws configure
cd C:\path\to\your\terraform\folder
terraform init
terraform plan
terraform apply
terraform output
terraform destroy   # when you're done
```

---

## Architecture Overview

| Component        | Type          | Details                        |
|------------------|---------------|--------------------------------|
| Web Server       | EC2 t3.large  | Ubuntu 24.04, Nginx, PHP 8.3   |
| Database         | RDS db.t3.large | MySQL 8.0, private subnet    |
| Web SG           | Security Group | Ports 22, 80, 443 open        |
| DB SG            | Security Group | Port 3306 from web SG only    |
| Storage          | gp3           | 20 GB allocated to RDS         |
| Backup Retention | RDS           | 7 days                         |

---

## Important Security Notes

- ⚠️ Restrict port 22 (SSH) to your own IP in production — change `cidr_blocks = ["0.0.0.0/0"]` to `["YOUR_IP/32"]`
- ⚠️ Use AWS Secrets Manager instead of a plaintext password for RDS in production
- ⚠️ Set `deletion_protection = true` and `skip_final_snapshot = false` for production databases
- ⚠️ Set `multi_az = true` for high availability in production

---

*Generated for Terraform LEMP Stack — Ubuntu 24.04 · PHP 8.3 · MySQL 8.0 on AWS*
