# AWS Migration and Cross-Region Disaster Recovery

To simulate a legacy workload, I set up a small Flask + PostgreSQL IT Asset Tracker with the application and database layers co-located on a single VirtualBox Ubuntu VM, seeded with 1,000 records. It stands in for a typical on-premises app: one server, manual setup, and no automation.

I then **migrated** it to AWS in a single cutover, using a **lift-and-shift** approach for the application (rehosted on EC2) and **replatforming** the database to managed Amazon RDS (a like-for-like migration, same PostgreSQL engine on both sides, using `pg_dump` and `pg_restore`). That turned one server into a **two-tier architecture**: the application on EC2 and the database on RDS in private subnets. I then **containerized** the app with Docker and moved it to **serverless ECS Fargate**, rebuilt the whole environment as code with **Terraform**, delivered it through **GitHub Actions CI/CD** authenticated with **OIDC** (no stored AWS keys), and tested **cross-region disaster recovery** from us-west-2 (Oregon) to us-east-2 (Ohio) with measured recovery times.

I did it in two passes: **manually first**, to understand and document every step (rehearsal, runbook, timed cutover, rollback), and then **automated**, to close the gaps the manual build left behind.

## From one server to two tiers

| | Before (simulated on-premises) | After (AWS) |
|---|---|---|
| Layout | One VM runs both the app and PostgreSQL (two layers, one physical tier) | Two physical tiers: the app and the database run on separate services |
| App tier | Flask on the VM's development server | EC2 first, then a Docker container on ECS Fargate (Gunicorn) |
| Data tier | PostgreSQL on the same VM | Amazon RDS for PostgreSQL in private subnets; only the app's security group can reach port 5432 |
| Setup | Manual | Terraform and CI/CD |
| Recovery | A VM-level snapshot | RDS snapshots and cross-region restore |

**Why separate the tiers?**
- **No resource contention.** On one server, the app and the database compete for the same CPU and memory.
- **Smaller blast radius and better security.** The database sits in private subnets with no internet route, and only the app can reach it.
- **Managed operations.** RDS handles backups, patching and snapshots, which is what made the disaster recovery work possible.
- **Independent changes.** I can redeploy or replace the app tier without touching the data.

At 1,000 records this split isn't needed for performance. I did it to practice the pattern used in real environments.

## Results at a glance

| Area | Result |
|---|---|
| Migration cutover downtime (VM to AWS) | 8 min 34 s, 1,000 records, checksum matched |
| Disaster recovery, manual drill | RTO 15 min 15 s |
| Disaster recovery, automated (single GitHub Actions workflow run) | RTO 10 min 51 s, about 29% faster |
| Recovery point (RPO) in the drill | about 3 h 24 min (age of the snapshot at the time of the drill) |
| Data integrity | MD5 checksum over all 1,000 records matched the baseline after the migration and after the DR restore |
| Cross-region snapshot copy | 2.8 GiB in about 1 minute |
| Infrastructure as code | The entire application environment (VPC and subnets, security groups, RDS, ECS Fargate, ECR, Secrets Manager) is defined in Terraform with S3 remote state and locking, and is created and destroyed on demand |
| Pipeline permissions | Deploy role scoped down from AdministratorAccess to a policy built from CloudTrail activity and validated by real Deploy and Recover runs |
| Container image scan | Nov 26, 2026: 0 Critical, 9 High, 5 Medium, 1 Undefined. All High findings are OpenSSL packages in the Debian base image with no vendor fix yet. |

**How to read the numbers.** RTO (recovery time objective) is measured from the moment the disaster is declared to the application answering a health check with all 1,000 records. RPO (recovery point objective) here is the age of the restored snapshot. The dataset is static, so no real data was lost in the drill.

## Architecture

### The migration

```mermaid
flowchart TB
  subgraph Before["Before: simulated on-premises (VirtualBox VM)"]
    VM["One Ubuntu VM<br/>Flask app + PostgreSQL"]
  end
  subgraph After["After: AWS two-tier architecture"]
    APP["App tier<br/>EC2, then ECS Fargate"]
    DB["Data tier<br/>Amazon RDS PostgreSQL<br/>private subnets"]
    APP --> DB
  end
  VM -->|"app rehosted"| APP
  VM -->|"pg_dump / pg_restore<br/>8 min 34 s cutover"| DB
```

### The AWS environment and disaster recovery

```mermaid
flowchart TB
  GH["GitHub Actions<br/>plan, build/scan/push, deploy, recover"]
  subgraph PRIMARY["us-west-2 (primary)"]
    ECR["ECR<br/>scan on push"]
    SM["Secrets Manager<br/>app database password"]
    subgraph VPC["VPC"]
      subgraph PUB["Public subnet"]
        TASK["ECS Fargate task<br/>Flask + Gunicorn"]
      end
      subgraph PRIV["Private subnets, 2 AZs"]
        RDS["RDS PostgreSQL 14"]
      end
    end
    ECR --> TASK
    SM --> TASK
        TASK -->|"port 5432<br/>app only"| RDS
  end
  subgraph DRR["us-east-2 (disaster recovery)"]
    SNAP["Copied RDS snapshot"]
    REC["Recovered stack<br/>Terraform + Recover workflow"]
    SNAP --> REC
  end
  GH -->|"OIDC, no stored keys"| PRIMARY
  GH -->|"Recover workflow"| REC
  RDS -->|"snapshot copy"| SNAP
```

**Design notes**

- **Two tiers.** The application and the database run on separate services. The database has no internet route, and only the application's security group can reach port 5432.
- **Secrets.** ECS injects the database password from AWS Secrets Manager into the container when it starts. It is never stored in the image or the code, and the task definition holds only a reference to the secret.
- **Cost tradeoff.** There is no NAT gateway or load balancer, so the Fargate task runs in a public subnet with a public IP to pull its image from ECR. A production design would use private subnets with an application load balancer and VPC endpoints or NAT.
- **Disaster recovery.** An RDS snapshot is copied to us-east-2. The Recover workflow rebuilds the whole stack there from that snapshot with Terraform.
- **Scope.** The app runs as a single task. There is no autoscaling and no multi-AZ database failover.

## Migration: from the simulated on-premises server to AWS

### 1. The baseline

- **Environment.** An Ubuntu 22.04 VM (2 vCPU, 5.8 GB RAM) standing in for an on-premises server, worked on from my laptop over VS Code Remote-SSH.
- **Workload.** A small Flask CRUD application ("IT Asset Tracker") and a PostgreSQL database (`assetdb`, table `assets`), seeded with 1,000 records. The app reads its database settings from environment variables.
- **Validation baseline.** Before touching anything I recorded the record count (1,000) and an MD5 checksum over all rows ordered by id. Seeding twice produced the same checksum, so I could trust it as a fixed reference. I also took a VM snapshot of this known-good state.

**Why PostgreSQL?** The data is relational, and the project is about migration, not application design. Running the same engine on the VM and on RDS made this a like-for-like migration, and `pg_dump`/`pg_restore` gave me a repeatable, timed cutover and a rollback path. It is open source, so there was no licensing cost.

### 2. The AWS foundation (built by hand first)

- **Account safety.** An AWS Budgets zero-spend alert, and an IAM user with MFA for all work (no root).
- **Network.** A custom VPC with one public subnet for the application, two private subnets in different Availability Zones for the database, an internet gateway and route tables. No NAT gateway, to avoid its cost; the database subnets have no internet route.
- **Security groups.** The application group allows SSH only from my IP. The database group allows port 5432 only from the application's security group, one security group referencing another instead of an IP range.
- **Database.** Amazon RDS for PostgreSQL 14, `db.t4g.micro`, Single-AZ, not publicly accessible, in a DB subnet group over the two private subnets, with 1-day backups. A separate non-admin `appuser` owns the application tables.
- **Application server.** An EC2 `t3.micro` running Ubuntu 24.04 in the public subnet (Ubuntu 22.04 was not offered as free-tier eligible).

![VPC resource map: one public subnet, two private database subnets, internet gateway](docs/images/vpc-resource-map.png)

### 3. The cutover

I did not go straight to production. I first **rehearsed** the whole sequence (dump, copy, restore, checksum), then wrote a **runbook** (pre-checks, cutover steps, a results table and a rollback plan), then ran the timed cutover. In outline:

1. `pg_dump -Fc` on the VM
2. Copy the dump to EC2 through my laptop
3. `pg_restore` into RDS
4. Point the application at RDS through environment variables
5. Validate the record count and checksum

| Measure | Result |
|---|---|
| Total downtime (stopwatch) | 8 min 34 s |
| `pg_restore` time | 0.107 s |
| Dump file size | 8.4 KB |
| Records after restore | 1,000 |
| Checksum vs baseline | Matched |

With a dump this small, the downtime is dominated by the manual steps (copying files, typing commands, validating), not by data volume. That is the main reason I later automated the process.

**Rollback.** The VM's database was left unchanged during the cutover, so the original VM remained a ready rollback target until the AWS side was validated.

**Proof of a clean migration: the same record count and checksum before and after.**

Before, on the simulated on-premises VM:

![Checksum on the source VM](docs/images/checksum-before-vm.png)

After, restored into RDS and queried from EC2:

![Checksum on RDS after pg_restore](docs/images/checksum-after-ec2.png)

## Containerization and serverless compute

After the migration, the app was still a process I had installed by hand on a server. The next step was to package it so it runs the same way anywhere.

### Docker image

- **Image.** A `Dockerfile` based on `python:3.12-slim` that installs pinned dependencies and runs the app under **Gunicorn** (2 workers), a production web server instead of Flask's development server. A `.dockerignore` keeps local files out of the image.
- **Size.** 217 MB on disk, 53.5 MB compressed in the registry. The build took about 10 seconds.
- **Test.** I built and ran it first on the EC2 instance (Docker 29.1.3), connected to the RDS database. The `/health` endpoint returned OK with 1,000 records, and the checksum matched the baseline.
- **Registry.** I pushed the image to a **private Amazon ECR** repository. EC2 pulled it using an **instance role**, so no AWS keys were stored on the server.

### Why serverless ECS Fargate (not Lambda)?

The app is a long-running Flask/Gunicorn web server, not a short event-driven function. Fargate runs that container as-is with no servers to patch or manage, so there was no need to rewrite the app for Lambda. I first ran a task manually in the console to prove the image works on Fargate, then moved the same setup into Terraform.

### What I learned

- **One push, three ECR entries.** A single `docker push` showed up as three entries: an image index plus the image manifest. This is a Docker build feature (provenance data), and I later disabled it in CI so ECR scanning works cleanly on a single image.
- **Fargate needs a route to pull the image.** With no NAT gateway (to avoid its cost), the manual Fargate task ran in the public subnet with a public IP. That works for a lab, but it is not what I would do in production.

![ECR after a single push: an image index plus two image manifests](docs/images/ecr-three-entries.png)

### Known gaps of this manual build

I treated the manual build as a first pass and wrote down what I would not ship:

| Gap in the manual build | What I did about it |
|---|---|
| Database password passed as a plain-text environment variable | Moved to AWS Secrets Manager in the Terraform build |
| Broad AWS-managed ECR policy on the EC2 role | Documented; CI uses narrowly scoped roles (see CI/CD section) |
| Default security groups and mutable image tags | Terraform creates dedicated security groups and an ECR repository with immutable tags |
| Fargate task in a public subnet with a public IP | Accepted for cost; production would use private subnets with an ALB and VPC endpoints or NAT |

## Infrastructure as code with Terraform

After building everything by hand, I rebuilt the same environment as **Terraform** code, so it can be created, tested and destroyed on demand. That made recovery repeatable and kept costs near zero between tests.

| Area | What Terraform defines |
|---|---|
| Network | VPC, one public subnet, two private database subnets in separate Availability Zones, internet gateway, route table. No NAT gateway. |
| Security | Dedicated application and database security groups. The database accepts port 5432 only from the application's security group. The VPC's default security group is managed by Terraform with all rules removed, so nothing can use it by accident. |
| Database | Amazon RDS for PostgreSQL in the private subnets: encrypted, not publicly accessible, Single-AZ. It can be created fresh or **restored from a snapshot** (used for DR). |
| Containers | Private ECR repository (immutable tags, scan on push), ECS cluster, Fargate task definition, CloudWatch log group |
| Secrets | A Secrets Manager secret for the application's database password |
| Optional | A bastion host, off by default, used only to validate a restored database during DR drills |

**State and structure**

- **Remote state.** Terraform state lives in an S3 bucket (versioned, encrypted, public access blocked) with native state locking, so two runs cannot change the same stack at once.
- **Two projects.** A small `bootstrap/` project holds what must outlive the app stack: the state bucket, the GitHub OIDC provider, the CI roles and the ECS task execution role. The `terraform/` project holds the application stack, which I destroy after every test.
- **One workspace per region.** The `default` workspace is Oregon (us-west-2) and the `dr` workspace is Ohio (us-east-2), so the same code builds either region.

### How secrets are handled

No password, key or token is stored in the repository. `.gitignore` excludes state files, `.tfvars`, `.env` and key files.

1. **Application database password.** It is stored as a GitHub **environment secret** (restricted to the `main` branch) and passed to Terraform at run time as an **ephemeral variable**. Terraform writes it to **AWS Secrets Manager** using a **write-only argument**, so the value is not saved in the Terraform state file.
2. **RDS admin password.** RDS generates and manages it in its own Secrets Manager secret (`manage_master_user_password`). I never see or store it. When the database is restored from a snapshot, the credentials come from the snapshot.
3. **Container access.** ECS injects the application secret into the container when it starts. The task execution role can read only that one secret, not every secret in the account.
4. **No AWS keys anywhere.** GitHub Actions authenticates to AWS with short-lived OIDC credentials (see the CI/CD section).

This fixes the biggest gap in the manual build, where the database password was a plain-text environment variable.

## CI/CD with GitHub Actions

Four workflows take Terraform and application changes from a pull request to AWS, and also run the disaster-recovery rebuild.

| Workflow | Starts when | What it does |
|---|---|---|
| **PR checks** | A pull request changes `terraform/` | Format check, `init`, `validate` and `plan`, using a read-only AWS role. I review the plan before merging. |
| **Build and push image** | A push to `main` changes `app/` (or a manual run with a region input) | Logs in to ECR, builds the Docker image and pushes it to the private repository. |
| **Deploy** | Manual run (image tag as input) | Checks the image exists in ECR, then runs `terraform init` and `apply` to build the stack in us-west-2. |
| **Recover** | Manual run (image tag and snapshot as inputs) | Starts a timer, then rebuilds the whole stack in **us-east-2 (Ohio)** from the copied RDS snapshot, starts the app, waits until it serves all 1,000 records and writes the measured RTO to the run summary. |

### Authentication: no stored AWS keys

GitHub Actions signs in to AWS with **OIDC**, which gives each run short-lived credentials. There are no AWS access keys in GitHub. Three separate IAM roles keep the jobs apart:

- **Plan role:** read-only, used by pull-request checks.
- **ECR push role:** can push images, and only from the `main` branch.
- **Deploy role:** used by Deploy and Recover, and only through the `production` GitHub environment, which is restricted to `main`.

### Reducing the deploy role's permissions

To get the pipeline working, the deploy role started with `AdministratorAccess`. Before treating the project as finished, I replaced it with a scoped policy:

1. **Recorded real activity.** I turned on CloudTrail, ran a real Deploy and a real Recover, then used **IAM Access Analyzer** to generate a draft policy from the API calls those runs actually made.
2. **Fixed the draft by testing.** The draft was incomplete (it does not capture some calls such as `iam:PassRole` or S3 data access) and had placeholder values. I reworked it into a policy limited to the needed services, the two regions, `tf-*` resource names and the Terraform state paths. Then I repeated the real runs and fixed each `AccessDenied` error one permission at a time.
3. **Closed a privilege-escalation path.** Letting a pipeline role create IAM roles can allow it to grant itself more access. I moved the ECS task execution role into the separate `bootstrap/` project. The deploy role can only read that one role and pass it to ECS.
4. **Removed `AdministratorAccess`.** Deploy and Recover both passed afterwards. The role has no delete permissions, so teardown is done only from my laptop.

**Known gaps.** Some EC2 and RDS actions still use a wildcard resource, limited by a region condition. The optional bastion host is not supported by the CI role. I would call this a scoped, tested policy, not a perfect least-privilege one.

### Container image scanning

ECR scans every pushed image. The latest scan (Nov 26, 2026) found **0 Critical, 9 High, 5 Medium and 1 Undefined**. All 9 High findings are OpenSSL packages in the Debian base image, and Debian had not published a fixed version when I checked. A fresh rebuild reduced the High count from 11 to 9. I accepted the remaining risk until the vendor fix is available, and the plan is to rebuild and rescan regularly.

### Approval control on deployments

Deploy and Recover are manual runs, and the `production` environment accepts only the `main` branch. Each run also pauses for a **required-reviewer approval** before the job starts, so no AWS credentials are issued until I approve it. Because this is a one-person project, I am the only reviewer, so this is a deliberate confirmation step, not a second pair of eyes. Administrators cannot bypass it.

## Cross-region disaster recovery

**Scenario:** the primary region, us-west-2 (Oregon), is lost. The goal is to bring the application back in us-east-2 (Ohio) with all of its data.

### Design

- **Data protection.** The RDS database is snapshotted and the snapshot is copied to us-east-2. The 2.8 GiB snapshot copy took about 1 minute. This copy is a **manual step** in my drills, not automated.
- **Standby cost.** Nothing runs in Ohio until a disaster is declared. Only the snapshot and a container image sit there, so the standby cost is storage only. This is a **backup-and-restore** (cold standby) design. It trades a longer recovery time for a very low cost.
- **Recovery.** Rebuild the network, database and Fargate service in Ohio from the snapshot, then check that the app serves all of its data.

### Two drills: manual, then automated

| | Manual drill | Automated drill (Recover workflow) |
|---|---|---|
| How | Console and CLI steps by hand | One GitHub Actions run using Terraform |
| **RTO** | **15 min 15 s** | **10 min 51 s** (about 29% faster) |
| **RPO** | About 3 h 24 min | About 3 h 24 min |
| Data check | 1,000 records, MD5 checksum matched the baseline | Same |

- **RTO (recovery time objective)** is the time from declaring the disaster until `/health` returned all 1,000 records in Ohio. The Recover workflow measures it itself with a start-of-run and end-of-run timestamp.
- **RPO (recovery point objective)** is the age of the snapshot I restored from. With a snapshot-based design, anything written after the last snapshot would be lost.
- **Integrity.** After each restore I compared the record count and an MD5 checksum over every row with the baseline taken before the migration. Both matched.

Most of the recovery time is the database restore itself: in the automated run, creating the RDS instance from the snapshot took 9 min 58 s of the 10 min 51 s total. Terraform cannot speed that part up. The automation removed the manual work around it (typing commands, wiring the network, finding the right values), which accounts for the 29% improvement over the manual drill.

![Recover workflow run summary: infrastructure up in 622 s, app serving all 1,000 records at 651 s](docs/images/recover-run-summary.png)

### Limits of this test

- The dataset is small and **static**, so the 3 h 24 min RPO represents snapshot age and no real data was lost. A live system would need continuous or more frequent backups to lower it.
- The snapshot copy to Ohio is manual and the container image is staged in Ohio before the drill. A production setup would automate both, for example with AWS Backup cross-region copy jobs.
- I did not test a Multi-AZ failover. The database is Single-AZ to keep costs low, and Multi-AZ is a documented design option only.
- RTO covers infrastructure and application recovery. DNS or traffic cutover to Ohio is not part of the measurement.

## Problems I solved (and ones I anticipated)

| Problem | Cause | Fix |
|---|---|---|
| GitHub Actions could not sign in to AWS | The role's trust policy did not match the exact subject (`sub`) claim in GitHub's OIDC token | Matched the trust policy to the token's real claim format |
| Pipeline failed with `AccessDenied` after removing admin rights (several times) | The first policy draft missed calls that Access Analyzer cannot see. RDS also creates its own admin-password secret using the caller's permissions, and restoring from a snapshot needs `ModifyDBInstance` | Read each error, added only the missing action or resource pattern, and re-ran Deploy and Recover until both passed |
| A rerun tried to delete and recreate the database | A failed database creation left it marked **tainted** in Terraform state, so the next apply planned a replacement. The scoped role has no delete rights | Ran `terraform untaint` in the correct workspace instead of granting delete permission |
| Anticipated: a role that can create roles can grant itself more access | While scoping the deploy role, I recognized that letting a pipeline role create IAM roles is a privilege-escalation path | Moved the ECS task execution role into `bootstrap/`. The deploy role can only read it and pass it to ECS |
| Anticipated: the Recover health check would be blocked by the app's firewall | The health check runs on a GitHub-hosted machine, but the security group allowed port 5000 only from my own IP | Designed the workflow to add a temporary rule for that one machine's address, run the check, and let the rule disappear when the stack is destroyed |
| ECR showed three entries for one image | Docker attached provenance data, creating an image index | Disabled provenance and SBOM output in the build so one image is pushed and scanned |

## Limitations and future work

- **Single-AZ database.** A Multi-AZ failover test was out of scope to control cost. It is a documented design option only.
- **Manual snapshot copy.** The cross-region copy is a manual step. Next step: automate it with AWS Backup cross-region copy.
- **Static dataset.** RPO reflects snapshot age. A live system needs more frequent or continuous backups.
- **Public subnet for Fargate.** Used to avoid NAT gateway cost. Production would use private subnets with a load balancer and VPC endpoints or NAT.
- **Deploy role scope.** Scoped and tested, not perfect: some EC2 and RDS actions use wildcard resources limited by region. Next step: IAM permissions boundaries.
- **Approval gate.** Deployments require approval, but with a single reviewer. A team setup would require a second person and block self-review.
- **Image vulnerabilities.** Rebuild and rescan when Debian ships the OpenSSL fix.
- **Maintenance.** Update GitHub Actions versions that still run on Node.js 20, and plan the upgrade from PostgreSQL 14 before its RDS end of standard support on Feb 28, 2027.

## Repository layout

```text
.github/workflows/   CI/CD workflows (PR checks, build and push, deploy, recover)
app/                 Flask application, Dockerfile, requirements
terraform/           Application stack (network, RDS, ECS Fargate, ECR, secrets)
bootstrap/           Long-lived foundations (state bucket, OIDC provider, CI roles, task role)
docs/images/         Screenshots used in this README
```

## Technologies

AWS (VPC, EC2, RDS PostgreSQL, ECS Fargate, ECR, Secrets Manager, IAM, S3) · Terraform · Docker · GitHub Actions CI/CD (OIDC) · PostgreSQL · Python / Flask

## About this project

This is a personal portfolio project built in a single AWS account. The on-premises server is simulated with a VM, and the dataset is small (1,000 records). The goal was to practice and measure a real migration and recovery workflow end to end, not to operate at production scale.

I used an AI assistant (Claude) for the sample application code and as a guide and reviewer while building the Terraform, workflows and documentation. I ran, tested and debugged every step myself.

© 2026 Kalpana Kumaravelu. All rights reserved.