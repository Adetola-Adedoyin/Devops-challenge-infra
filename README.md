# DevOps Challenge — Infrastructure

AWS infrastructure for the DevOps Challenge application, provisioned with Terraform and deployed via GitHub Actions.

---

## Table of Contents

- [Infrastructure Overview](#infrastructure-overview)
- [Repository Structure](#repository-structure)
- [Resources Created](#resources-created)
- [Design Decisions](#design-decisions)
- [Terraform Variables](#terraform-variables)
- [Outputs](#outputs)
- [Getting Started](#getting-started)
- [CI/CD Pipeline](#cicd-pipeline)
- [GitHub Secrets](#github-secrets)
- [CloudWatch Monitoring](#cloudwatch-monitoring)

---

## Infrastructure Overview

This repository provisions and manages all AWS infrastructure required to run the application. It is fully decoupled from the application repository — infrastructure and application deployments are triggered and versioned independently.

**Terraform version:** >= 1.6.0
**AWS provider:** ~> 5.0
**State backend:** S3 with AES256 encryption and versioning

---

## Repository Structure

```
devops-challenge-infra/
├── bootstrap.sh                    # Creates S3 state bucket (Linux/macOS/WSL)
├── bootstrap.ps1                   # Creates S3 state bucket (Windows PowerShell)
├── terraform/
│   ├── main.tf                     # Root module — provider, backend, module calls
│   ├── variables.tf                # Input variables
│   ├── outputs.tf                  # Output values
│   ├── terraform.tfvars.example    # Example variable values (safe to commit)
│   ├── .gitignore                  # Excludes state files and secrets
│   └── modules/
│       └── ec2/
│           ├── main.tf             # EC2, IAM, and security group resources
│           ├── variables.tf        # Module input variables
│           ├── outputs.tf          # Module outputs
│           └── user_data.sh        # Bootstrap script — installs Docker and CloudWatch agent
└── .github/
    └── workflows/
        └── infrastructure.yml      # Terraform plan and apply pipeline
```

---

## Resources Created

| Resource | Description |
|---|---|
| `aws_instance` | Ubuntu 24.04 LTS EC2 instance (t2.micro by default) |
| `aws_security_group` | Opens ports 22 (SSH) and 5000 (application) |
| `aws_iam_role` | EC2 role with `CloudWatchAgentServerPolicy` attached |
| `aws_iam_instance_profile` | Binds the IAM role to the EC2 instance |

---

## Design Decisions

**Dynamic AMI resolution:** The AMI is resolved at plan time using a data source that always fetches the latest Ubuntu 24.04 LTS image from Canonical (`099720109477`). No AMI IDs are hardcoded, so the configuration remains valid as AWS releases new images.

**Encrypted storage:** The root EBS volume uses gp3 with encryption enabled. Detailed instance monitoring is also enabled.

**Remote state:** Terraform state is stored in S3 with AES256 encryption and versioning enabled. This allows safe concurrent access and state recovery.

**Separate repositories:** Infrastructure and application are managed in separate repositories. This means infrastructure changes do not trigger application redeployments and vice versa. Each concern is deployed, reviewed, and rolled back independently.

**IAM role on the instance:** The EC2 instance is assigned an IAM role at creation time with the `CloudWatchAgentServerPolicy` attached. This grants the instance permission to write logs and metrics to CloudWatch without storing AWS credentials on the server.

**Bootstrap via user_data:** On first boot, the instance automatically installs Docker and the CloudWatch agent via a shell script passed as `user_data`. No SSH login is required to prepare the instance.

---

## Terraform Variables

| Variable | Default | Description |
|---|---|---|
| `aws_region` | `us-east-1` | AWS region to deploy into |
| `project_name` | `devops-challenge` | Name prefix applied to all resources |
| `instance_type` | `t2.micro` | EC2 instance type |
| `key_name` | — | Name of an existing AWS key pair for SSH access |

---

## Outputs

| Output | Description |
|---|---|
| `instance_public_ip` | Public IP of the EC2 instance |
| `instance_id` | EC2 instance ID |
| `ssh_command` | Ready-to-use SSH command |

After a successful `terraform apply`, copy the `instance_public_ip` value and add it as the `EC2_PUBLIC_IP` secret in the application repository before triggering the application pipeline.

---

## Getting Started

### Prerequisites

- [Terraform](https://developer.hashicorp.com/terraform/install) >= 1.6.0
- [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/install-cliv2.html) configured with appropriate credentials
- An existing AWS key pair

### 1. Create the S3 State Bucket

Run this once from the root of this repository. It only needs to be done once per environment.

```powershell
# Windows
.\bootstrap.ps1 -BucketName "devops-challenge-tfstate" -Region "us-east-1"
```

```bash
# Linux / macOS / WSL
chmod +x bootstrap.sh
./bootstrap.sh devops-challenge-tfstate us-east-1
```

The script creates the bucket with versioning, AES256 encryption, and public access blocked.

### 2. Configure Variables

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars` and fill in your values. At minimum, `key_name` must be provided.

### 3. Initialise and Deploy

```bash
terraform init \
  -backend-config="bucket=devops-challenge-tfstate" \
  -backend-config="region=us-east-1"

terraform plan
terraform apply
```

Terraform prints the instance public IP and a ready-to-use SSH command on completion.

### 4. Wait for Bootstrap to Complete

The instance runs `user_data.sh` on first start. This installs Docker and the CloudWatch agent and takes approximately 2 to 3 minutes. Progress can be monitored over SSH:

```bash
ssh -i your-key.pem ubuntu@<instance_public_ip>
tail -f /var/log/cloud-init-output.log
```

### 5. Tear Down

```bash
terraform destroy
```

This removes all resources created by Terraform. The S3 state bucket is not destroyed by this command as it was created by the bootstrap script.

---

## CI/CD Pipeline

**Trigger:** push to `main`

```
Push to main
      |
      v
  [terraform job]  <- requires "production" environment
   |- terraform init (with S3 backend config)
   |- terraform fmt -check
   |- terraform validate
   |- terraform plan
   +- terraform apply
```

The `production` environment can be configured in **Settings > Environments** to require a reviewer before the apply step runs.

After a successful pipeline run, copy the `instance_public_ip` from the job output and update the `EC2_PUBLIC_IP` secret in the application repository.

---

## GitHub Secrets

Navigate to **Settings > Secrets and variables > Actions** in this repository and add:

| Secret | Description |
|---|---|
| `AWS_ACCESS_KEY_ID` | AWS access key ID |
| `AWS_SECRET_ACCESS_KEY` | AWS secret access key |
| `AWS_REGION` | AWS region (e.g. `us-east-1`) |
| `TF_STATE_BUCKET` | Name of the S3 bucket created by the bootstrap script |
| `EC2_KEY_NAME` | Name of the AWS key pair (without `.pem`) |

---

## CloudWatch Monitoring

The CloudWatch agent is installed and configured automatically by `user_data.sh` on first boot. No manual setup is required.

### Log Groups

| Log Group | Source |
|---|---|
| `/devops-challenge/syslog` | `/var/log/syslog` — system logs |
| `/devops-challenge/cloud-init` | `/var/log/cloud-init-output.log` — bootstrap logs |
| `/devops-challenge/app` | Docker container logs (via `--log-driver=awslogs`) |

### Metrics Collected

| Metric | Interval |
|---|---|
| CPU usage (idle, user, system) | 60s |
| Memory used % | 60s |
| Disk used % (`/`) | 60s |

Logs and metrics are accessible in the AWS Console under **CloudWatch > Log groups** and **CloudWatch > Metrics > CWAgent**.
