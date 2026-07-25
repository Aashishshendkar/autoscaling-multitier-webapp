# 📈 Auto-Scaling Multi-Tier Web Application — ALB + RDS + ElastiCache

A production-style, self-scaling web architecture that grows and shrinks capacity
automatically based on real traffic, backed by a highly available database and a shared
session cache — so no single server failure or traffic spike takes the app down.

---

## 🧩 The Problem

An e-commerce app runs on a fixed number of servers. During sale events, traffic spikes hard
and the app slows to a crawl or crashes — while during quiet hours, those same fixed servers
sit mostly idle, wasting money. On top of that, user sessions were tied to whichever server
handled the first request, so if that server went down, the user got logged out.

## ✅ The Solution

An Auto Scaling Group behind an Application Load Balancer that adds or removes instances
based on live CPU load, a Multi-AZ RDS database for a highly available data layer, and a
shared Redis cache so session data survives regardless of which instance serves a request.

---

## 🏗️ Architecture

| Layer | Component | Role |
|---|---|---|
| Entry point | **Application Load Balancer** | Distributes incoming HTTP traffic across all healthy instances |
| Compute | **Auto Scaling Group + Launch Template** | Runs 2–6 EC2 instances, scaling based on a CPU target-tracking policy |
| Shared state | **ElastiCache (Redis)** | Stores session data outside individual instances, so any instance can serve any user |
| Data | **Amazon RDS (Multi-AZ)** | Primary database with automatic failover to a standby in a second Availability Zone |
| Network | **Custom VPC** | Public subnets for the ALB, private subnets for app servers, RDS, and Redis |
| Monitoring | **CloudWatch Alarms** | Tracks CPU utilization and feeds the scaling policy |

**Traffic flow:**
```
User → ALB → Target Group → (any) App Instance → Redis (session) / RDS (data)
```

**Scaling flow:**
```
CPU rises across ASG → CloudWatch metric crosses target → Target Tracking Policy
   → New instance launched from Launch Template → Registers with ALB Target Group
   → Traffic distributes across the larger fleet
```

---

## ⚙️ What's in `terraform/`

- **`main.tf`** — full infrastructure: VPC (public + private subnets across 2 AZs), Internet
  Gateway, NAT Gateway, security groups (ALB / App / RDS / Redis, each scoped to only the
  traffic it needs), the ALB + target group + listener, a Launch Template + Auto Scaling
  Group with a CPU target-tracking scaling policy, a Multi-AZ RDS instance, an ElastiCache
  Redis cluster, and a CloudWatch alarm for high CPU.
- **`variables.tf`** — all configurable inputs (instance type, min/max/desired capacity, CPU
  target, DB engine/class, Redis node type) with sensible defaults.
- **`outputs.tf`** — ALB DNS name, ASG name, RDS endpoint, Redis endpoint, VPC ID.

## 🖥️ What's in `scripts/user-data.sh`

The bootstrap script every new instance runs on launch: installs and starts Nginx, creates a
`/health` endpoint for the ALB's health checks, and serves a simple index page showing the
instance ID — useful for visually confirming that requests are actually being load-balanced
across different instances.

---

## 🔐 Security Design

- Each security group only accepts traffic from the specific layer above it: ALB accepts
  public HTTP, App servers only accept traffic from the ALB's security group, and RDS/Redis
  only accept traffic from the App security group — no layer is reachable except through the
  one immediately in front of it.
- App servers, RDS, and Redis all sit in private subnets with no public IP.
- RDS storage is encrypted at rest, with automated backups retained for 7 days.
- The database password is passed in as a sensitive Terraform variable (via `terraform.tfvars`
  or an environment variable) — it is never hardcoded in version-controlled files.

## 📊 Why Target Tracking Scaling (not simple/step scaling)

A target-tracking policy tells the Auto Scaling Group to simply "keep average CPU near 60%"
and lets AWS work out how many instances that requires, scaling both up and down smoothly.
This avoids manually tuning scale-up/scale-down thresholds and cooldowns by hand, which is
what simple or step scaling policies would require.

---

## 📸 Proof / Screenshots

**Auto Scaling Group — instances running**
![ASG Instances Running](screenshots/asg-instances-running.png)
Desired capacity 2, both instances `InService` and `Healthy` across two Availability Zones.

**ALB Target Group — health status**
![ALB Target Health](screenshots/alb-target-health.png)
Both registered instances showing `Healthy` — confirms the ALB can actually route traffic to them.

**Scaling in action — CPU spike triggers scale-out**
![Scaling In Action](screenshots/scaling-in-action.png)
CloudWatch shows CPU crossing the 70% alarm threshold, and the Activity log confirms a new
instance was launched in response, taking desired capacity from 2 → 3.

**RDS — Multi-AZ status**
![RDS Multi-AZ Status](screenshots/rds-multi-az-status.png)
`Multi-AZ: Yes`, status `Available`, with a secondary AZ (`ap-south-1b`) standing by for failover.

**ElastiCache — Redis cluster status**
![Redis Cluster Status](screenshots/redis-cluster-status.png)
Primary + Replica nodes both `available`, encryption in-transit and at-rest both enabled.

**Load test results**
![Load Test Response](screenshots/load-test-response.png)
20,000 requests at 200 concurrency — 0 failed requests, ~671 requests/sec sustained while the
ASG was actively scaling.

---

## 🗂️ Repo Structure
```
project-6-autoscaling-multitier-webapp/
├── README.md
├── terraform/
│   ├── main.tf
│   ├── variables.tf
│   └── outputs.tf
├── scripts/
│   └── user-data.sh
└── screenshots/
    ├── asg-instances-running.png
    ├── alb-target-health.png
    ├── scaling-in-action.png
    ├── rds-multi-az-status.png
    ├── redis-cluster-status.png
    └── load-test-response.png
```

## 🛠️ Tech Stack
`Amazon EC2` · `Auto Scaling Group` · `Application Load Balancer` · `Amazon RDS (Multi-AZ)` ·
`Amazon ElastiCache (Redis)` · `Amazon VPC` · `CloudWatch` · `Terraform`

## 💡 What This Demonstrates
- Designing a real multi-tier architecture (web / cache / data) instead of a single flat layer
- Using target-tracking auto scaling to handle unpredictable traffic without manual intervention
- Making sessions stateless at the instance level via an external cache, a core pattern for
  horizontally scalable applications
- Building database high availability (Multi-AZ) into the architecture from day one, not as
  an afterthought
- Applying layered security groups so each tier is only reachable from the tier directly in
  front of it

## 🚀 How to Deploy
```bash
cd terraform
terraform init
terraform plan -var="db_password=<your-secure-password>"
terraform apply -var="db_password=<your-secure-password>"
```
After apply completes, grab the ALB DNS name from the Terraform outputs and open it in a
browser — refreshing repeatedly should show different instance IDs as the ALB load-balances
across the fleet.
