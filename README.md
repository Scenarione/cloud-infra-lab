# Cloud Security & Hardened Edge Infrastructure Lab (AWS + Terraform + OWASP WAF)

Production-style, reproducible 2-tier **AWS Cloud Infrastructure & Cloud Security** project deployed to **Asia Pacific (Mumbai) `ap-south-1`** (multi-region capable) using modular **Terraform**, **AWS CloudTrail + VPC Flow Logs** into an encrypted 90-day S3 audit bucket, **OWASP ModSecurity CRS v4 WAF**, hardened **Ubuntu 24.04 LTS** (IMDSv2, encrypted `gp3`, UFW, Fail2ban, key-only SSH + AWS SSM), **Prometheus + Grafana** private observability, and a full **DevSecOps CI pipeline** (Gitleaks + Trivy IaC + Trivy Container CVE).

## Architecture

```mermaid
flowchart TB
    Internet["Internet (HTTPS 443 / HTTP 80)"] --> IGW["AWS Internet Gateway"]
    Admin["Admin /32 IP (SSH 22 + Tunnel)"] --> IGW

    subgraph VPC["AWS VPC 10.20.0.0/16 (ap-south-1 Mumbai)"]
        subgraph EdgeSubnet["snet-edge 10.20.1.0/24 (AZ-a, Public)"]
            IGW --> EdgeSG["Security Group: sg-edge\nAllow 80/443; SSH /32 Only; Scoped Egress"]
            EdgeSG --> EdgeEC2["Hardened Ubuntu 24.04 EC2 (t3.small)\nIMDSv2 + Encrypted gp3 + IAM SSM Role + UFW + Fail2ban"]
            subgraph DockerEdge["Docker: edge_net"]
                Nginx["Nginx 1.27\nTLS 1.2/1.3, Rate Limit (429), Headers"]
                WAF["OWASP ModSecurity CRS v4 WAF\nBlocks SQLi, XSS, LFI (HTTP 403)"]
                API["FastAPI (non-root UID 10001)\nread_only + cap_drop ALL"]
                Nginx --> WAF --> API
            end
            subgraph DockerInternal["Docker: internal_net (internal: true)"]
                PG["PostgreSQL 16\n(No Host Port)"]
                Prom["Prometheus 2.55\n(127.0.0.1:9090)"]
                Graf["Grafana 11.3\n(127.0.0.1:3000)"]
                NE["Node Exporter + cAdvisor"]
                API --> PG
                Prom --> API
                Prom --> NE
                Graf --> Prom
            end
            EdgeEC2 --> DockerEdge
        end

        subgraph DataSubnet["snet-data 10.20.2.0/24 (AZ-b, Strictly Private)"]
            DataSG["Security Group: sg-data\nAllow 5432 from sg-edge Only"]
            S3EP["S3 Gateway VPC Endpoint (Free, No NAT GW)"]
            DataSG --> S3EP
        end
    end

    VPC -. "VPC Flow Logs (ALL)" .-> AuditS3["Encrypted S3 Audit Bucket\nPublic Access Blocked + HTTPS-Only\n90-Day Retention (CCA s.26)"]
    CT["AWS CloudTrail\n(SHA-256 Log Validation)"] --> AuditS3
```

## Defense-in-Depth Security Controls (5 Layers)
1. **Cloud Network & Identity (`modules/network`, `modules/security`):**
   - Multi-AZ 2-tier VPC (`snet-edge` public, `snet-data` strictly private with free S3 Gateway Endpoint avoiding ~$32/mo idle NAT GW spend).
   - Terraform `validation` rejects `0.0.0.0/0` SSH; `/32`-restricted SSH + scoped Security Group egress + SG-to-SG reference (`sg-edge` -> `sg-data:5432`).
   - Least-privilege EC2 IAM Role with `AmazonSSMManagedInstanceCore` (zero-SSH Session Manager).
2. **Cloud Detection & Audit (`modules/audit`):**
   - **AWS CloudTrail** with SHA-256 log file validation (`enable_log_file_validation = true`, free 1st management trail).
   - **AWS VPC Flow Logs (`ALL` traffic)** capturing accepted & rejected packets.
   - Centralized **encrypted S3 Audit Bucket** (all 4 Public Access Blocks enabled, versioning, HTTPS-only `DenyInsecureTransport` policy, **90-day lifecycle retention** aligned with Thailand's Computer Crime Act s.26).
   - Toggleable **AWS GuardDuty** detector (`enable_guardduty = true` for 30-day free trial).
3. **Host Hardening (`modules/compute`, `cloud-init`):**
   - IMDSv2 strictly required (`http_tokens = "required"`), encrypted `gp3` EBS volume, UFW default-deny firewall, Fail2ban `sshd` jail, key-only SSH (`PermitRootLogin no`).
4. **Edge WAF & Container Isolation (`stack/`):**
   - **Nginx 1.27** (TLS 1.2/1.3, HSTS, `X-Frame-Options`, `X-Content-Type-Options`, `10r/s` rate limit returning `429`, `/metrics` blocked with `403`).
   - **OWASP ModSecurity CRS v4** inline WAF blocking SQLi, XSS, and Path Traversal/LFI with `403` and JSON audit logs.
   - Non-root (`UID 10001`), `read_only: true`, `cap_drop: ALL` FastAPI container; PostgreSQL isolated on `internal: true` network with zero host ports; Grafana/Prometheus bound strictly to `127.0.0.1`.
5. **DevSecOps CI Pipeline (`.github/workflows/infra-ci.yml`):**
   - **Gitleaks** secret scanning, `terraform fmt/validate`, **Trivy IaC** misconfiguration scan, **Trivy Container Image CVE** scan (`HIGH`/`CRITICAL` fail build), `shellcheck`, and Docker Compose validation.

## Local Quickstart & Live Security Verification (Docker Desktop)

```powershell
cd stack
Copy-Item .env.example .env
docker compose up -d --build
cd ..

# 1. Functional & observability smoke test (5 checks)
.\scripts\smoke-test.ps1

# 2. Live OWASP WAF, security headers & rate-limit attack simulation (6 checks)
.\scripts\security-test.ps1
```

Open Grafana at `http://127.0.0.1:3000` (credentials from `stack/.env`) to view the pre-provisioned **Cloud Edge Infrastructure Overview** dashboard.

## Deploy Live to AWS (`ap-south-1` Mumbai — AWS Free Plan Compatible)

1. **Authenticate AWS CLI (IAM user, never root keys):**
   ```powershell
   aws configure
   # Default region: ap-south-1
   aws sts get-caller-identity
   ```
2. **Generate an SSH key (if `~/.ssh/id_ed25519.pub` does not exist yet):**
   ```powershell
   ssh-keygen -t ed25519 -f "$HOME\.ssh\id_ed25519" -C "cloud-infra-lab"
   ```
3. **Configure variables with your current public `/32` IP:**
   ```powershell
   cd terraform
   Copy-Item terraform.tfvars.example terraform.tfvars
   $myIp = (Invoke-RestMethod https://api.ipify.org) + "/32"
   (Get-Content terraform.tfvars) -replace '203\.0\.113\.10/32', $myIp | Set-Content terraform.tfvars
   ```
4. **Provision AWS infrastructure (measure cold-start time for README/resume metrics):**
   ```powershell
   terraform init
   terraform plan -out tfplan
   Measure-Command { terraform apply tfplan }
   ```
5. **Deploy container + OWASP WAF stack & run both test suites:**
   ```powershell
   $ip = terraform output -raw edge_public_ip
   bash ../scripts/deploy-stack.sh $ip ubuntu
   ..\scripts\smoke-test.ps1 -BaseUrl "https://$ip"
   ..\scripts\security-test.ps1 -BaseUrl "https://$ip"
   ```
6. **Verify CloudTrail + VPC Flow Logs landing in your encrypted S3 audit bucket:**
   ```powershell
   $bucket = terraform output -raw audit_bucket_name
   aws s3 ls "s3://$bucket/" --recursive
   ```
7. **View private Grafana over SSH tunnel (zero public exposure):**
   ```powershell
   ssh -N -L 3000:127.0.0.1:3000 -L 9090:127.0.0.1:9090 ubuntu@$ip
   ```
8. **Tear down cleanly to preserve credits:**
   ```powershell
   cd terraform
   terraform destroy -auto-approve
   ```

## Cost Estimate (AWS `ap-south-1` Mumbai)
- `t3.small` EC2 (2 vCPU, 2 GiB RAM): ~$0.024/hr (~$17/mo if left running 24/7; pennies for weekend testing)
- 30 GB encrypted `gp3` EBS volume + attached Elastic IP: ~$3/mo prorated hourly
- S3 Gateway Endpoint + CloudTrail (1st management trail) + AWS Budgets ($15/mo alert): **$0.00**
- VPC Flow Logs to S3 + S3 audit storage (MBs in lab): **~$0.01–$0.05**
- Always run `terraform destroy` when finished testing.

## Verified Live Deployment Results (`ap-south-1`)
| Verification Check | Measured Result |
|---|---|
| Terraform full cold-start (`36` AWS resources) | **64.3 s** (`0` errors, `1` command) |
| `cloud-init` hardening + 8-container stack deploy | **93 s** (`821 MB` RAM used / `0 MB` swap on `t3.small`) |
| Functional & DB smoke suite (`smoke-test.ps1`) | **5/5 PASS** (HTTP 301, HTTPS `/healthz` + Postgres, `/metrics` 403, `POST`/`GET /api/events`) |
| Security & OWASP CRS v4 WAF suite (`security-test.ps1`) | **6/6 PASS** (4 security headers, SQLi/LFI/XSS blocked `403`, `/metrics` `403`, `13/35` burst -> `429`) |
| External port exposure scan | `80`, `443` **OPEN**; `3000` (Grafana), `5432` (PostgreSQL), `9090` (Prometheus) **FILTERED** |
| Host hardening & IMDSv2 check | `IMDSv1` -> **HTTP 401**, UFW **active** (`/32` SSH only), Fail2ban **active** |
| Observability & AWS Cloud Audit | Prometheus **4/4 targets UP**; encrypted 90-day S3 bucket receiving CloudTrail `.json.gz` + VPC Flow Logs |
