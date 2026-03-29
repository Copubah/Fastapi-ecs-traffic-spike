# FastAPI on ECS Fargate with Auto Scaling

A containerized FastAPI app deployed on AWS ECS Fargate with an Application Load Balancer, step-based auto scaling, optional RDS PostgreSQL, and CloudWatch monitoring.

## Architecture

```
                        ┌─────────────────────────────────────────────┐
                        │                   VPC                        │
                        │                                              │
  Internet ──► ALB ──► │  ECS Fargate tasks (private subnets)        │
               (public) │       ↕  auto scales 2–10 tasks             │
                        │                                              │
                        │  RDS PostgreSQL multi-AZ (private subnets)  │
                        └─────────────────────────────────────────────┘
                                        │
                              CloudWatch Alarms
                                        │
                                   SNS → Email
```

| Component | Detail |
|---|---|
| App | FastAPI + uvicorn, port 80 |
| Container | python:3.10-slim, ~150MB |
| Compute | ECS Fargate (256 CPU / 512 MB) |
| Scaling | Step scaling: +2 tasks at CPU > 60%, -1 task at CPU < 30% |
| Database | RDS PostgreSQL 15, multi-AZ (optional) |
| Alerts | SNS email for CPU, latency, and 5xx errors |

---

## Prerequisites

| Tool | Version | Install |
|---|---|---|
| AWS CLI | any | `aws configure` with appropriate IAM permissions |
| Terraform | >= 1.5 | https://developer.hashicorp.com/terraform/install |
| Docker | any | https://docs.docker.com/get-docker/ |
| k6 | any | `brew install k6` or https://k6.io/docs/get-started/installation/ |

Your IAM user/role needs permissions for: ECR, ECS, EC2 (VPC/SG/ALB), RDS, CloudWatch, SNS, IAM.

---

## Step 1 — Build and push to ECR

From the project root (`fastapi-ecs/`):

```bash
export AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export AWS_REGION=us-east-1
export REPO=fastapi-ecs

# Create the ECR repository (only needed once)
aws ecr create-repository --repository-name $REPO --region $AWS_REGION

# Authenticate Docker to ECR
aws ecr get-login-password --region $AWS_REGION \
  | docker login --username AWS --password-stdin \
    $AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com

# Build, tag, and push
docker build -t $REPO .
docker tag $REPO:latest $AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com/$REPO:latest
docker push $AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com/$REPO:latest
```

> Tip: on Apple Silicon, add `--platform linux/amd64` to the `docker build` command to ensure compatibility with Fargate.

---

## Step 2 — Deploy infrastructure

```bash
cd terraform

terraform init

terraform apply \
  -var="ecr_image_uri=$AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com/$REPO:latest" \
  -var="alert_email=you@example.com"
```

To skip RDS and save cost during testing:

```bash
terraform apply \
  -var="ecr_image_uri=..." \
  -var="alert_email=you@example.com" \
  -var="enable_rds=false"
```

Terraform will output:

```
alb_dns_name = "fastapi-ecs-alb-xxxx.us-east-1.elb.amazonaws.com"
rds_endpoint = "fastapi-ecs-db.xxxx.us-east-1.rds.amazonaws.com:5432"
```

Check your inbox and confirm the SNS subscription to start receiving alerts.

---

## Step 3 — Verify the deployment

Wait ~60 seconds for tasks to become healthy, then:

```bash
curl http://<alb_dns_name>/
# Expected: {"status":"ok"}
```

You can also check task health in the console or via CLI:

```bash
aws ecs describe-services \
  --cluster fastapi-ecs-cluster \
  --services fastapi-ecs-service \
  --query 'services[0].{desired:desiredCount,running:runningCount,pending:pendingCount}'
```

---

## Step 4 — Run the load test

```bash
cd k6

ALB_URL=http://<alb_dns_name> k6 run load_test.js
```

The test runs through these stages:

| Stage | Duration | Virtual Users | Purpose |
|---|---|---|---|
| Ramp up | 30s | 0 → 20 | Warm up |
| Spike | 1m | 20 → 100 | Trigger scale-out |
| Hold | 2m | 100 | Observe scaling |
| Ramp down | 1m | 100 → 20 | Begin recovery |
| Cool down | 2m | 20 → 0 | Observe scale-in |

Thresholds: p95 latency < 500ms, error rate < 1%.

---

## Step 5 — Observe auto scaling

Run these in a separate terminal while the load test is active:

```bash
# Poll task count every 10 seconds
watch -n 10 "aws ecs describe-services \
  --cluster fastapi-ecs-cluster \
  --services fastapi-ecs-service \
  --query 'services[0].{desired:desiredCount,running:runningCount}'"
```

```bash
# Check alarm states
aws cloudwatch describe-alarms \
  --alarm-names fastapi-ecs-cpu-high fastapi-ecs-cpu-low \
  --query 'MetricAlarms[*].{Name:AlarmName,State:StateValue,Threshold:Threshold}'
```

```bash
# Tail ECS logs
aws logs tail /ecs/fastapi-ecs --follow
```

What to expect:

- CPU climbs above 60% → `fastapi-ecs-cpu-high` alarm fires → +2 tasks added (60s cooldown)
- Tasks stabilize, CPU drops below 30% → `fastapi-ecs-cpu-low` fires → -1 task removed (120s cooldown)
- Task count stays between 2 (min) and 10 (max)
- New tasks take ~30–60s to register as healthy in the target group

---

## Updating the app

After making code changes, rebuild and push a new image, then force a new ECS deployment:

```bash
docker build -t $REPO .
docker tag $REPO:latest $AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com/$REPO:latest
docker push $AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com/$REPO:latest

aws ecs update-service \
  --cluster fastapi-ecs-cluster \
  --service fastapi-ecs-service \
  --force-new-deployment
```

---

## Tear down

```bash
cd terraform

terraform destroy \
  -var="ecr_image_uri=placeholder" \
  -var="alert_email=you@example.com"
```

> Note: ECR images are not managed by Terraform. Delete the repository manually if needed:
> ```bash
> aws ecr delete-repository --repository-name fastapi-ecs --force
> ```

---

## Cost estimate (us-east-1, approximate)

| Resource | ~Monthly Cost |
|---|---|
| ECS Fargate (2 tasks, 256 CPU / 512 MB) | ~$15 |
| Application Load Balancer | ~$18 |
| NAT Gateway | ~$35 |
| RDS db.t3.micro multi-AZ | ~$30 |
| CloudWatch + SNS | ~$2 |
| Total (with RDS) | ~$100 |

Disable RDS and reduce to 1 NAT Gateway for dev/test to cut costs significantly.
