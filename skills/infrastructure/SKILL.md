---
name: infrastructure
description: Use when writing or reviewing Terraform, Terragrunt, AWS infrastructure or CI/CD — three-file modules (main.tf/variables.tf/outputs.tf), root.hcl/env.hcl/terragrunt.hcl layout, dependency blocks with mock_outputs, mandatory tags, SQS/Lambda/S3/Firehose/IAM/SageMaker components, ECR deploy scripts, CI security templates, Docker. Load for any infra, deploy or pipeline-config change, a new module or environment, or a plan touching shared tags or state.
---

# Infrastructure the way a principal engineer builds it

Grounded in the repo's `terraform-terragrunt` rules and the `devops/infrastructure/**` trees of the verifier service, the create-decision API and the contextual matcher.

## The principle
The module is the unit of change; the environment is an input. Every change should be reviewable in the plan, reproducible from remote state, and safe to apply to any environment.

**Why it matters.** When modules carry environment values, dev and prod stop being the same code. When dependencies lack mocks, `plan` only works after someone applied something else. When tags and IAM are improvised, nobody can answer who owns a resource or what it can reach. The first cost is a failed plan; the later cost is an incident nobody can reproduce.

## The layout
Why: the three-file module is a stable contract — variables in, resources inside, outputs out — and root/env inheritance is what lets one module run in every account. Environment literals in a module, or a stack without a root, break that contract for the next environment.

```
devops/infrastructure/
├── root.hcl              # remote state (S3 + DynamoDB lock), provider, default tags
├── modules/              # main.tf + variables.tf + outputs.tf
│   ├── lambda/
│   ├── sqs/
│   ├── s3/
│   ├── iam/
│   └── firehose/
└── environments/
    ├── env.hcl           # name_prefix, vpc, tags
    └── <env>/<component>/terragrunt.hcl   # dev, staging, prod
```

- Every module has **exactly three files**: `main.tf`, `variables.tf`, `outputs.tf`.
- `terragrunt.hcl` order: include `root` → include `env` (`expose = true`) → `terraform { source = "${dirname(find_in_parent_folders("root.hcl"))}/modules/<name>" }` → `dependency` blocks → `inputs`.
- Components: `sqs-input`, `sqs-dlq`, `sqs-s3-events`, `lambda-verifier`, `lambda-fanout`, `iam`, `firehose`, `model-gateway`, `cloudwatch-dashboard`, `s3-input-records`, `ecr`, `ecs-api`, `sagemaker`, `sagemaker-execution-role`, `secrets`, `eventbridge`, `glue`, `s3-table`.
- One environment per AWS account. Add one by copying a folder and changing `env.hcl`, the state bucket and the lock table; encoding the environment in a name may be redundant, either is fine.

**✅ Positive example**
```hcl
include "root" { path = find_in_parent_folders("root.hcl") }
include "env" {
  path   = find_in_parent_folders("env.hcl")
  expose = true
}
dependency "sqs_input" {
  config_path  = "../sqs-input"
  mock_outputs = { queue_arn = "arn:aws:sqs:us-west-2:123456789012:mock-input" }
}
inputs = {
  event_source_arn = dependency.sqs_input.outputs.queue_arn
  tags = merge(include.env.locals.tags, { Component = "lambda-verifier" })
}
```

**❌ Negative example**
```hcl
terraform { source = "../../../modules/lambda" }        # breaks under run-all
dependency "sqs_input" { config_path = "../sqs-input" }  # no mock_outputs
inputs = { environment = "dev" }                         # env literal in the module call
# Fresh account: plan fails — "dependency sqs_input has not been applied".
```

**Critical-thinking prompts:** If I delete this environment's state tomorrow, can `plan` still run? What does a new environment change — one `env.hcl`, or every `terragrunt.hcl`?

## Terraform rules
Why: a plan is the review surface. Headers, typed variables, described outputs, gated optional resources and mocked dependencies make that surface readable before anything is applied.

- **Comment headers** use the exact box:
  ```hcl
  # -----------------------------------------------------------------------------
  # Section Name
  # -----------------------------------------------------------------------------
  # Description of what this section does.
  # -----------------------------------------------------------------------------
  ```
- **Variables** have `description`, `type` and a `default` when optional. **Outputs** carry `description`.
- **Optional resources** use `count = var.enable_x ? 1 : 0`; optional nested blocks use `dynamic "vpc_config" { for_each = var.vpc_subnet_ids != null ? [1] : [] }`.
- **Dependencies** always carry `mock_outputs` so `plan` runs without applying:
  ```hcl
  dependency "sqs_input" {
    config_path = "../sqs-input"
    mock_outputs = {
      queue_arn = "arn:aws:sqs:us-west-2:123456789012:mock-input"
      queue_url = "https://sqs.us-west-2.amazonaws.com/123456789012/mock-input"
    }
  }
  ```
- **Naming:** `{project}-{environment}-{component}` (`verifier-dev-match-response`); lowercase hyphenated components prefixed by resource type; role `{name_prefix}-lambda-role`; policy `{role}-{scope}`.
- **Tags** merge from environment locals: `tags = merge(include.env.locals.tags, { Component = "component-name" })`. Required keys: `Project`, `Environment`, `ManagedBy = terragrunt`, `Owner`, `Repo`.
- **Security:** `sqs_managed_sse_enabled = true`; IAM actions scoped to specific resources (never `*`); log retention set; VPC config for internal resources (MSK, RDS); never commit real VPC, subnet or security-group ids — placeholders only.
- **Prohibited:** the `terraform` CLI (use `terragrunt`), hardcoded environment values in modules, resources without the standard tags, dependencies without `mock_outputs`, editing generated files (`backend.tf`, `provider.tf`, `aws_module.tf`).
- **Commands:** `terragrunt init`, `terragrunt plan`, `terragrunt apply`, `terragrunt apply --all`, `terragrunt validate`, `terraform fmt -recursive modules/`, `terragrunt hclfmt devops/infrastructure/`.
- **New infrastructure:** module first, then dev, then apply and promote to prod. "Use VPC configuration when accessing internal resources." Add an environment by copying a folder and updating `env.hcl`, the state bucket and the lock table.

**✅ Positive example**
```hcl
# -----------------------------------------------------------------------------
# Verifier queue
# -----------------------------------------------------------------------------
# Holds the SQS pointer from S3 events; payloads stay in S3.
# -----------------------------------------------------------------------------
variable "queue_name" {
  description = "Name of the input queue."
  type        = string
}
output "queue_arn" {
  description = "ARN of the input queue."
  value       = aws_sqs_queue.this.arn
}
```

**❌ Negative example**
```hcl
variable "queue_name" {}            # no description, no type: callers guess, plan fails
output "queue_arn" {
  value = aws_sqs_queue.this.arn    # no description: consumers cannot tell what they receive
}
```

**✅ Positive example**
```hcl
locals { name_prefix = "${var.project}-${var.environment}-lambda-verifier" }
resource "aws_lambda_function" "this" {
  function_name = local.name_prefix
  role          = aws_iam_role.this.arn
  tags          = merge(var.tags, { Component = "lambda-verifier" })
}
resource "aws_iam_role" "this" {
  name = "${local.name_prefix}-lambda-role"
  tags = var.tags
}
```

**❌ Negative example**
```hcl
resource "aws_lambda_function" "this" {
  function_name = "verifier-dev-match-response"  # hardcoded: staging collides
  # no tags: owner and cost queries miss the function
}
data "aws_iam_policy_document" "sqs" {
  statement {
    actions   = ["sqs:*"]
    resources = ["*"]                             # any queue, any account
  }
}
# A second environment fails to deploy (name exists); least-privilege review rejects the policy.
```

**Critical-thinking prompts:** If a new engineer reads only the variables and outputs, can they call this module without opening `main.tf`? What breaks when a second environment applies it in the same account? Which is cheaper to change later — the queue name or the consumer's expectation of it?

## AWS building blocks
Why: the same shapes recur — bucket → queue → function, DLQ plus alarm, scoped role, retention. Naming the shape first makes its failure mode and its cost visible before a resource is written.

| Need | Shape |
| --- | --- |
| Input | S3 bucket + S3 event notification → SQS; queue policy keyed on `SourceArn` |
| Message size | SQS is small; payload to S3, queue carries the pointer |
| Retry/failure | DLQ per queue + redrive policy + CloudWatch alarm |
| Compute | Lambda + event source mapping, or ECS service behind an API |
| LLM | Bedrock via the model gateway; `model-gateway` component, proxy tags per env |
| Model | SageMaker serverless endpoint (CPU first) → GPU endpoint; execution role |
| Audit | Firehose delivery stream → S3; retention and lifecycle |
| Logs/metrics | CloudWatch log groups with retention; dashboard component |
| Secrets | `secrets` module; LLM `secretsmanager` secret (`LLM_SECRET_NAME`) |
| Model artifacts | ECR repository + image, build/push scripts, packaged model tar |

- **Data flow:** `lambda-fanout` → `input-records` S3 → SQS → Lambda → Kafka; Firehose audit bucket; S3 lifecycle (7 days) as backup cleanup.
- **Scaling:** ECS auto-scaling and API autoscaling come after a load test (`api`); min healthy threshold; do not guess numbers.
- **Infra MRs** change Terraform, Terragrunt, README and the rules file in one MR; apply on dev, promote stateful changes to prod manually.

**✅ Positive example**
```hcl
resource "aws_sqs_queue" "input" {
  name                       = "${var.name_prefix}-sqs-input"
  sqs_managed_sse_enabled    = true
  visibility_timeout_seconds = var.lambda_timeout + 30  # >= consumer timeout
}
resource "aws_sqs_queue_redrive_policy" "input" {
  queue_url = aws_sqs_queue.input.id
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = 3
  })
}
data "aws_iam_policy_document" "queue" {
  statement {
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.input.arn]
    principals { type = "Service", identifiers = ["s3.amazonaws.com"] }
    condition {
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = [aws_s3_bucket.input.arn]
    }
  }
}
```

**❌ Negative example**
```hcl
resource "aws_sqs_queue" "input" {
  name = "${var.name_prefix}-sqs-input"   # no SSE, no DLQ, default 30s visibility timeout
}
# A 60s Lambda is redelivered while it is still running; a poison message is
# retried forever; any bucket can send to the queue.
```

**✅ Positive example**
```hcl
resource "aws_cloudwatch_metric_alarm" "dlq" {
  alarm_name          = "${local.name_prefix}-dlq-depth"
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateNumberOfMessagesVisible"
  dimensions          = { QueueName = aws_sqs_queue.dlq.name }
  period              = 300
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  datapoints_to_alarm = 1
  treat_missing_data  = "notBreaching"
  alarm_description   = "Messages reached the DLQ; inspect before retrying."
}
```

**❌ Negative example**
```hcl
resource "aws_appautoscaling_target" "api" {
  min_capacity = 2
  max_capacity = 200   # guessed before any load test: overpays at idle, throttles at peak
}
```

**Critical-thinking prompts:** What is the largest payload — if it is 300 KB, what does the queue carry and where does the body live? Who drains the DLQ, and what wakes them? Which alarm fires on a normal deploy, and how do you know?

## Docker, builds and deployment
Why: the image is what the environment runs, and the deploy script is the only step that should move it. Layer caching keeps feedback short; a non-root image and a fixed tag remove two incident classes.

- Multi-stage `Dockerfile` with named targets (`api-runtime`, `consumer-lambda`); build args for pip/uv; copy `pyproject.toml` + `uv.lock` first for layer caching.
- `devops/builder/build.sh`, `run.sh`; keep `.dockerignore` current; non-root image; install from the lock file; `uv sync --frozen`.
- Deploy scripts (`deploy-consumer.sh`) build and push the image to ECR; they do **not** run Terragrunt or apply infrastructure.
- Image tags include the environment; deploy-script argument defaults are in the README; tests check the exact image name ("This is the wrong image name.").
- `docker compose --profile test up --build --abort-on-container-exit` for tests; `uv run pytest` for the local fast loop.

**✅ Positive example**
```dockerfile
FROM python:3.12-slim AS base
WORKDIR /app
RUN useradd --create-home --uid 10001 app

FROM base AS api-runtime
COPY pyproject.toml uv.lock ./
RUN uv sync --frozen --no-dev
COPY src/ ./src/
USER app
CMD ["uv", "run", "uvicorn", "app.main:app", "--host", "0.0.0.0"]

FROM base AS consumer-lambda
COPY pyproject.toml uv.lock ./
RUN uv sync --frozen --no-dev
COPY src/ ./src/
USER app
CMD ["python", "-m", "app.consumer"]
```

**❌ Negative example**
```dockerfile
FROM python:3.12
COPY . .
RUN pip install -r requirements.txt   # no lock file: every source edit busts the cache
USER root                             # the container runs as root
# The same commit builds two different images a week apart; an escape is root.
```

**✅ Positive example**
```bash
#!/usr/bin/env bash
set -euo pipefail
: "${IMAGE_TAG:?set IMAGE_TAG to the commit sha}"
docker buildx build --target consumer-lambda \
  --tag "${ECR_REPO}:${IMAGE_TAG}" --push .
echo "pushed ${ECR_REPO}:${IMAGE_TAG}; apply the Terragrunt unit separately"
```

**❌ Negative example**
```bash
docker build -t consumer .
docker push consumer:latest     # mutable tag: push changes code with no plan diff
terragrunt apply -auto-approve   # deploy script also changes infrastructure
# The plan is never reviewed, and rollback means "rebuild an older commit".
```

**Critical-thinking prompts:** What does rollback look like — redeploy an older tag, or re-run Terraform? Which layer changes on a code-only commit, and how long does CI spend rebuilding it?

## 2025–2026 additions
Why: containers, GPU endpoints and Lake Formation brought new failure modes — a rejected package type, a wrong scaling metric, an out-of-order batch. These are the shapes a principal engineer reached for as the platform moved.

- **Lambda container image from ECR**, not a zip: `package_type = "Image"`, `image_uri`, `function_version` tag; "Note: runtime, handler and layers are not valid for Image package type". The deploy script builds with buildx, pushes to ECR, writes `terraform.tfvars` and runs `terragrunt run-all apply`; a checked-in `devops/builder/Dockerfile` (pyenv + tfenv + terragrunt + AWS CLI, non-root) makes the build reproducible.
- **SageMaker:** serverless CPU (`ServerlessInferenceConfig`) → real-time GPU endpoint (`ml.g5.xlarge`, later `ml.g6.2xlarge`); autoscaling on `SageMakerVariantInvocationsPerInstance` with `autoscaling_target_utilization = 100` (requests per instance, not a 0–1 fraction); delete the `OverheadLatency` alarm (cold start only); the model execution role must match the role on the target endpoint config; the shared endpoint stack owns the endpoint, SNS and alarms, the generated project owns only the model and inference component.
- **Ephemeral storage**: `ephemeral_storage_size` (512 default; 1024/4096 for the verifier when pattern rules load).
- **EKS / IRSA:** `aws-irsa` Terraform module, service-account annotation `eks.amazonaws.com/role-arn`, IAM policy scoped to the bucket (`s3:PutObject`, `s3:GetObject`, `s3:ListBucket`); ECS Fargate + ALB + Grafana Alloy sidecar remote-writing `/metrics`. Vault session-manager sidecar on the Deployment, secrets fetched by an init script (or IRSA) — not Spring Cloud Vault.
- **Env var names:** `AWS_REGION` was renamed `AWS_REGION_LOCATION` because `AWS_REGION` is reserved by Lambda. Locals from a common Terragrunt remote state expose shared SNS topic ARNs; each environment tree is copied (dev → staging → prod) with its own state bucket, lock table and Vault groupspace.
- **Alarms and dashboards:** one alarm per failed SFN execution (>=1 fail per period) and one for "no successful executions in a long time" (successful <=0 over 2–4 h); `period` is the window in seconds; `treat_missing_data = "notBreaching"`; `datapoints_to_alarm = 1`; two SNS topics, `smoke` and `fire`; the dashboard has sections, a `$catalogId` variable and a DLQ row. Alarm descriptions can be informal ("Or don't. It is your choice.", "Get it back in operation!!") — the alarm name still says what failed.
- **SQS / S3:** S3 event notification → SQS → Lambda with the payload in S3 ("Adjust fanout logic due to sqs msg size limit"); the DLQ is created before the input queue; visibility timeout >= Lambda timeout; S3 lifecycle as a backup (7–30 days); SSE on; public access blocked; bucket policy for IRSA.
- **Glue + Lake Formation:** `terraform_data` + `local-exec` around `aws lakeformation grant-permissions` with `# ponytail: workaround for hashicorp/terraform-provider-aws#40724 — replace with aws_lakeformation_permissions once catalog_resource_id ships.`; Iceberg `MERGE ... WHEN MATCHED AND source.creation_dt < target.creation_dt THEN UPDATE SET` stops out-of-order batches regressing.

**✅ Positive example**
```hcl
resource "aws_lambda_function" "verifier" {
  function_name = local.name_prefix
  package_type  = "Image"
  image_uri     = "${var.ecr_repository_url}:${var.image_tag}"
  role          = aws_iam_role.lambda.arn
  memory_size   = 1024
  timeout       = 60
  # runtime, handler and layers are not valid for Image package type
  tags = merge(var.tags, { Component = "lambda-verifier", FunctionVersion = var.function_version })
}
```

**❌ Negative example**
```hcl
resource "aws_lambda_function" "verifier" {
  package_type = "Image"
  runtime      = "python3.12"  # provider rejects: runtime is not valid for Image package type
  handler      = "app.handler"
  image_uri    = "${var.ecr_repository_url}:latest"  # mutable tag; push changes code, no plan diff
}
```

**✅ Positive example**
```hcl
module "sagemaker_inference" {
  source                         = "../../modules/sagemaker-inference"
  autoscaling_target_utilization = 100  # requests per instance, not a 0-1 fraction
  # metric: SageMakerVariantInvocationsPerInstance
}
```

**❌ Negative example**
```hcl
module "sagemaker_inference" {
  source                         = "../../modules/sagemaker-inference"
  autoscaling_target_utilization = 0.7  # copied a CPU target; this metric counts requests per instance
  alarms                         = ["OverheadLatency"]  # cold-start only; fires on every scale-out
}
# The variant scales out on the first request; the latency alarm pages during normal cold starts.
```

**Critical-thinking prompts:** Which of these values changes without a Terraform plan — a mutable image tag, an autoscaling target? What would disprove the load-test number: a larger payload, a cold start, a burst? When SageMaker shares an endpoint across models, who owns the alarm?

## CI/CD
Why: cheap checks first keeps the pipeline short for the author; the Terragrunt wrapper and a manual apply keep the plan reviewable; secret detection keeps credentials out of YAML.

- CI security templates: SAST + Secret Detection, `secret_detection` with `SECRET_DETECTION_ENABLED: 'true'`; CI variable values live in the CI settings, not in YAML.
- CI scripts live in `devops/cicd/` (`run_tg.yml` for Terragrunt runs); Terraform runs go through `terragrunt`, not `terraform`.
- Stages: sync → lint → format-check → typecheck → test → build → deploy (per environment). `pre-commit` config lives in the repo.
- Fix build failures by cause in a focused commit on the same branch ("Fix typecheck: invalid param and lambda powertools", "Fix ci").
- Cheap checks first: `uv run vulture`, `uv run ruff check .`, `uv run ruff format --check .`, `uv run mypy .`, `uv run pytest`; then `docker build .`.
- Cold start / perf work: Docker image layers, GPU inference, the packaged model (`cache` step), endpoint instance count and HPA after the load test.
- `.tg_shared_vars`; a `fetch-aws-credentials` job writes `aws_credentials.env` as a dotenv artifact for the DVC pull build; a `test` profile keeps the compose test command consistent.
- GitLab is the source example: a manual job behind a protected environment maps to GitHub Environments with required reviewers; OIDC replaces static keys in both.

**✅ Positive example**
```yaml
include:
  - template: Security/SAST.gitlab-ci.yml
  - template: Security/Secret-Detection.gitlab-ci.yml
variables:
  SECRET_DETECTION_ENABLED: "true"
stages: [sync, lint, format-check, typecheck, test, build, deploy]
tg_plan:
  stage: build
  script:
    - terragrunt plan -input=false --terragrunt-non-interactive
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"
tg_apply:
  stage: deploy
  script:
    - terragrunt apply -input=false $([[ "$TERRAGRUNT_ACTION" == *apply* ]] && echo "-auto-approve") --terragrunt-non-interactive
  when: manual
```

**❌ Negative example**
```yaml
variables:
  AWS_SECRET_ACCESS_KEY: "..."     # secret value in YAML: visible in forks, logs and history
  TERRAGRUNT_ACTION: apply
deploy:
  script:
    - terraform apply -auto-approve   # bypasses the wrapper and the MR plan
# The first fork opens a merge request with the credentials in the diff.
```

**Critical-thinking prompts:** What runs on a fork MR with no secrets? Which job fails first, and how quickly does the author see why? Which slow job does not need the network — and why does it run before the fast checks?

## How to adapt this to another stack
The invariants survive the tool: a module takes inputs and returns outputs; the environment is an input; plan before apply; permissions scoped to one resource; every resource carries the tags.

- **Pulumi / CDK:** a component resource is the module; stack config is `env.hcl`; one stack per account. Stack references are the dependency — check that `pulumi preview` / `cdk diff` works before the referenced stack is deployed. Enforce tags and IAM with a Policy Pack or `cdk-nag`.
- **GCP / Azure:** labels (GCP) or tags (Azure) carry the same `Project`, `Environment`, `ManagedBy`, `Owner`, `Repo` keys. The root backend becomes a GCS bucket + lock or Azure Storage container; IAM maps to service accounts and RBAC role assignments on one resource scope.
- **On-prem queues / Kubernetes:** DLQ, visibility timeout and encryption have analogues (DLQ topic, ack deadline, encryption at rest); the Helm chart is the module and values files are the environment. Keep probe and limit defaults in values, not in the chart template.
- **GitHub Actions vs GitLab CI:** plan on PR, apply behind an environment with required reviewers, use OIDC instead of stored keys, keep SAST/secret scanning and cheap-first stages.

**✅ Positive example**
```hcl
# main.tf — the contract to carry to Pulumi/CDK/GCP/Azure
locals {
  tags = {
    Project = var.project, Environment = var.environment
    ManagedBy = "terraform", Owner = var.owner, Repo = var.repo
  }
}
resource "aws_s3_bucket" "input" {
  bucket = "${var.project}-${var.environment}-input-records"
  tags   = local.tags
}
```

**❌ Negative example**
```hcl
resource "aws_s3_bucket" "input" {
  bucket = "verifier-dev-input"  # hardcoded environment; staging cannot reuse this module
}
# The staging and dev stacks target one bucket name; the second apply fails or shares data.
```

**Critical-thinking prompt:** Which part of this design is specific to the tool, and which is the invariant to carry over — plan before apply, no environment literals, least privilege? How would you check the invariant on a tool you have never used?

## Pushback
What a principal engineer rejects, with the why attached:

- `terraform` CLI instead of the wrapper (`terragrunt`) — loses the included state, tags and wiring.
- Hardcoded environment values in modules — the module stops being reusable.
- Resources without the standard tags — owner and cost queries miss them.
- Dependency blocks without `mock_outputs` — `plan` only works after an apply.
- Hand-edited generated files (`backend.tf`, `provider.tf`, `aws_module.tf`).
- Untagged or unencrypted buckets or queues, without a stated reason.
- `*` IAM actions or `*` resources — over-permission, not least privilege.
- Alarms and autoscaling numbers without a load test — the threshold is a guess.
- Deploy scripts that also apply infrastructure, or push a mutable `latest` tag.
- A new environment that skips its own state bucket and lock table.

**✅ Positive example**
```hcl
data "aws_iam_policy_document" "lambda_s3" {
  statement {
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = ["${aws_s3_bucket.input.arn}/*"]
  }
}
# Review question: "Which bucket does the function need? A wildcard here lets
# one compromised function read every bucket in the account."
```

**❌ Negative example**
```hcl
data "aws_iam_policy_document" "lambda_s3" {
  statement {
    actions   = ["s3:*"]
    resources = ["*"]
  }
}
# Review response: "No — scope this to the input bucket; the function only reads that prefix."
```

**Critical-thinking prompt:** What would you reject in this MR, and which rejection can you put as a question plus a snippet instead of a preference? What would the author have to change?

## Checklist
- [ ] Module has exactly `main.tf`, `variables.tf`, `outputs.tf`; headers, variable descriptions/types/defaults, output descriptions.
- [ ] Optional resources gated by `count`/`dynamic`; `terragrunt validate` passes.
- [ ] `terragrunt.hcl` includes root + env, points at the module, has dependencies with `mock_outputs`, inputs merge the env tags.
- [ ] Names follow `{project}-{env}-{component}`; resources carry `Component`.
- [ ] IAM scoped to ARNs; SSE on; log retention set; public access blocked; no secrets or real account ids in the repo.
- [ ] The repo's rules file and the README follow the change.
- [ ] `terragrunt plan` is clean on dev; the deploy script pushed only the image, not infrastructure.
- [ ] No `terraform apply`, no hardcoded ids, no hand-edited generated or lock files.
- [ ] A new environment has its own state bucket, lock table and Vault groupspace.
- [ ] Alarms and scaling numbers trace to a load test or a named assumption.

## Related skills
| Skill | Use it for |
| --- | --- |
| `principal-software-engineer:delivery` | Planning a change from branch to production, with rollback |
| `principal-software-engineer:observability` | Choosing metrics, logs, traces and alarms for a component |
| `principal-software-engineer:code-review` | Review comments on an infra or deploy diff |
| `principal-software-engineer:coding` | Language and repo conventions the build steps run |
| `principal-software-engineer:system-design` | Choosing the services before writing a module |
| `principal-software-engineer:testing` | The fast local loop and contract tests before build |
| `principal-software-engineer:playbook` | The overall way a principal engineer works |
