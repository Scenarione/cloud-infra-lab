# Cloud Infra Lab (AWS + Terraform + Docker + Monitoring)

Clean, reproducible **AWS Cloud Infrastructure** lab provisioned with flat, readable **Terraform** (`network.tf`, `ec2.tf`, `logging.tf`), featuring **IAM SSM Session Manager**, **VPC Flow Logs** to an encrypted 90-day **S3 bucket**, a free **S3 Gateway VPC Endpoint**, a containerized **Nginx TLS -> FastAPI -> isolated PostgreSQL** stack with **Prometheus + Node Exporter + Grafana** host/API monitoring and alert rules, and **GitHub Actions** CI (Terraform validation, Gitleaks, Trivy Container CVE scan).

## Architecture

```mermaid
flowchart TB
    Internet["Internet (HTTP 80 / HTTPS 443)"] --> IGW["AWS Internet Gateway"]
    Admin["Admin /32 IP (SSH 22 + Tunnel)"] --> IGW

    subgraph VPC["AWS VPC 10.20.0.0/16"]
        subgraph PublicSubnet["Public Subnet 10.20.1.0/24 (AZ-a)"]
            IGW --> SG["Security Group\n80/443 Public; SSH /32 Only"]
            SG --> EC2["Ubuntu 24.04 EC2 (t3.small)\nIAM SSM Role + IMDSv2 + Encrypted gp3 + UFW + Fail2ban"]

            subgraph AppNet["Docker: app_net"]
                Nginx["Nginx 1.27\nHTTPS TLS 1.2/1.3 + Rate Limit"]
                API["FastAPI (non-root)\n/healthz, /api/events, /metrics"]
                Prom["Prometheus + Alert Rules\n(127.0.0.1:9090)"]
                NE["Node Exporter\n(Host CPU/RAM/Disk)"]
                Graf["Grafana (127.0.0.1:3000)"]
                Nginx --> API
                Prom --> API
                Prom --> NE
                Graf --> Prom
            end

            subgraph DBNet["Docker: db_net (internal: true)"]
                PG["PostgreSQL 16\n(No Host Port)"]
                API --> PG
            end

            EC2 --> AppNet
        end

        subgraph PrivateSubnet["Private Subnet 10.20.2.0/24 (AZ-b)"]
            S3EP["S3 Gateway VPC Endpoint\n(Free — No NAT GW)"]
        end
    end

    VPC -. "VPC Flow Logs (ALL)" .-> LogsS3["Encrypted S3 Logs Bucket\nPublic Blocked + HTTPS-Only\n90-Day Lifecycle"]
```

## Repo Layout

```text
terraform/
  providers.tf     # AWS provider & default tags
  variables.tf     # Region, /32 SSH IP validation, instance size
  network.tf       # VPC, public/private subnets (2 AZs), IGW, S3 Gateway Endpoint, Security Group
  ec2.tf           # IAM SSM Role, Ubuntu 24.04 AMI, SSH key, EC2 (IMDSv2 + gp3), Elastic IP
  logging.tf       # Encrypted private S3 bucket (90-day lifecycle, HTTPS-only) + VPC Flow Logs
  cloud-init.yaml  # Auto-installs Docker, UFW firewall, Fail2ban, key-only SSH
  outputs.tf       # Prints VPC ID, public IP, IAM role ARN, S3 bucket, SSH/SSM/Grafana commands
stack/
  docker-compose.yml   # 6 containers: Nginx, FastAPI, Postgres, Prometheus, Node Exporter, Grafana
  nginx/               # HTTPS TLS 1.2/1.3 reverse proxy + /metrics 403 block + 429 rate limit
  app/                 # Non-root FastAPI + PostgreSQL + Prometheus metrics
  monitoring/          # Prometheus + alert_rules.yml + auto-provisioned 6-panel Grafana dashboard
scripts/
  deploy-stack.sh      # Uploads stack/ over SSH and starts Docker Compose
  smoke-test.ps1       # 5-check end-to-end verification script
.github/workflows/
  ci.yml               # Gitleaks secret scan, Terraform validate, Docker build, Trivy CVE scan
```

## Run & Test Locally (< 1 Minute)

```powershell
cd stack
Copy-Item .env.example .env
docker compose up -d --build
cd ..
.\scripts\smoke-test.ps1
```

Open Grafana at `http://127.0.0.1:3000` (credentials in `stack/.env`).

## Deploy to AWS (`terraform apply`) & Tear Down

```powershell
# 1. Authenticate AWS CLI (IAM user)
aws configure

# 2. Configure your public /32 IP
cd terraform
Copy-Item terraform.tfvars.example terraform.tfvars
$myIp = (Invoke-RestMethod https://api.ipify.org) + "/32"
(Get-Content terraform.tfvars) -replace '203\.0\.113\.10/32', $myIp | Set-Content terraform.tfvars

# 3. Provision VPC + IAM + EC2 + S3 Flow Logs (~1 min)
terraform init
terraform plan
terraform apply

# 4. Deploy Docker stack & run smoke test
$ip = terraform output -raw public_ip
bash ../scripts/deploy-stack.sh $ip ubuntu
..\scripts\smoke-test.ps1 -BaseUrl "https://$ip"

# 5. Access private Grafana via SSH tunnel (or keyless shell via SSM)
ssh -N -L 3000:127.0.0.1:3000 -L 9090:127.0.0.1:9090 ubuntu@$ip
# Keyless AWS SSM shell: terraform output -raw ssm_session_command

# 6. Verify VPC Flow Logs landing in encrypted S3 bucket
aws s3 ls "s3://$(terraform output -raw logs_bucket_name)/" --recursive

# 7. Tear down cleanly ($0/hr ongoing cost)
terraform destroy -auto-approve
```
