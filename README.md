# DevOps Winter Arc - Day 59: Terraform CI/CD with GitHub Actions

Automated Infrastructure as Code (IaC) validation pipeline built with **GitHub Actions** and **Terraform**. This workflow automatically verifies formatting, initializes providers locally, validates configuration syntax, and generates execution plans on every `push` and `pull_request` to `main`—without provisioning cloud infrastructure or requiring cloud credentials.

---

## Architecture Overview

![Terraform CI/CD Architecture](screenshots/architecture-diagram.png)

### How the Pipeline Works
1. **Developer & Git Workflow:** Changes are developed on a feature branch (`test-ci-checks`) and pushed to GitHub to open a Pull Request targeting `main`.
2. **GitHub Actions CI Pipeline:** An ephemeral `ubuntu-latest` runner executes the `terraform-check` job sequentially across 6 steps (`Checkout Code` → `Setup Terraform` → `Format` → `Initialize` → `Validate` → `Plan`).
3. **Branch Protection & Merge Gate:** Branch protection rules on `main` block direct pushes and prevent merging Pull Requests until `terraform-check` passes with a green status check.
4. **Security Boundary:** The pipeline runs with read-only repository permissions (`contents: read`), uses `-backend=false` and `-lock=false`, and intentionally excludes `terraform apply`.

---

## Repository Structure

```text
day-59-terraform-cicd/
├── .github/
│   └── workflows/
│       └── terraform-ci.yml        # GitHub Actions CI workflow definition
├── screenshots/
│   ├── architecture-diagram.png    # Pipeline & Git workflow architecture diagram
│   ├── 01-passing-run-main.png     # Initial passing workflow run on main
│   ├── 02-failed-ci-check.png      # Failed formatting check on feature branch/PR
│   ├── 03-fixed-passing-run.png    # Passing workflow run after running terraform fmt
│   └── 04-pr-checks-passed.png     # Pull Request showing all CI checks passed
├── .gitignore                      # Excludes .terraform/, *.tfstate, and *.tfvars
├── main.tf                         # Terraform configuration (local_file resource)
└── README.md                       # Project documentation, runbook & interview notes
```

---

## Workflow Configuration (`.github/workflows/terraform-ci.yml`)

```yaml
name: Terraform CI

on:
  push:
    branches: [ "main" ]
  pull_request:
    branches: [ "main" ]

permissions:
  contents: read

jobs:
  terraform-check:
    runs-on: ubuntu-latest

    steps:
      - name: Checkout Code
        uses: actions/checkout@v4

      - name: Setup Terraform
        uses: hashicorp/setup-terraform@v3

      - name: Format
        run: terraform fmt -check -recursive

      - name: Initialize
        run: terraform init -backend=false

      - name: Validate
        run: terraform validate

      - name: Plan
        run: terraform plan -input=false -lock=false
```

---

## Step-by-Step Implementation Runbook

### Step 1: Initialize Repository & `.gitignore`
Set up the project directory and add `.gitignore` rules so state files, provider binaries, and sensitive variable files are never committed:
```bash
mkdir -p .github/workflows screenshots
git init -b main
```
Key `.gitignore` exclusions:
```gitignore
.terraform/
*.tfstate
*.tfstate.*
*.tfvars
crash.log
```

### Step 2: Create Terraform Configuration (`main.tf`)
Configured a self-contained `hashicorp/local` resource so `validate` and `plan` execute cleanly in CI without cloud credentials:
```hcl
terraform {
  required_version = ">= 1.5.0"

  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

resource "local_file" "ci_demo" {
  content  = "Terraform CI/CD pipeline validation test"
  filename = "${path.module}/output.txt"
}
```

### Step 3: Push Initial Workflow & Verify Passing Run
1. Created `.github/workflows/terraform-ci.yml` and pushed the initial commit to `main` (using a GitHub Personal Access Token with the `workflow` scope enabled).
2. Verified in the **Actions** tab that all 6 steps (`Checkout Code`, `Setup Terraform`, `Format`, `Initialize`, `Validate`, `Plan`) completed with green checkmarks.

### Step 4: Test CI Failure & Recovery via Pull Request
1. Created a feature branch (`test-ci-checks`) and introduced an intentional HCL alignment error in `main.tf`.
2. Pushed the branch and opened a Pull Request targeting `main`.
3. Confirmed the CI check failed at the **Format** step (`terraform fmt -check -recursive` exited with code `3`).
4. Ran `terraform fmt` locally, committed the fix, and pushed to `test-ci-checks`.
5. Verified the Pull Request automatically re-triggered the workflow, passed all checks, and merged cleanly into `main`.

### Step 5: Configure Branch Protection Rules
Under **Settings → Branches → Branch protection rules** for `main`:
* Enabled **Require a pull request before merging** to block direct pushes to `main`.
* Enabled **Require status checks to pass before merging** and selected **`terraform-check`** as a required check so broken code cannot be merged.

---

## Execution Screenshots

### 1. Successful Actions Run on `main`
![Successful Actions Run](screenshots/01-passing-run-main.png)

### 2. Failed CI Check on Unformatted Code
![Failed CI Run](screenshots/02-failed-ci-check.png)

### 3. Passing Actions Run After Formatting Fix
![Corrected Passing Run](screenshots/03-fixed-passing-run.png)

### 4. Pull Request Quality Gate Passed
![Pull Request CI Check](screenshots/04-pr-checks-passed.png)

---

## Workflow Anatomy & Security Explanations

### Triggers, Permissions, Runner, Jobs & Steps
* **Triggers (`on`):** Configured for `push` and `pull_request` events targeting `main`. Pull request runs validate proposed changes prior to merge, while push runs verify the integrated state of `main`.
* **Permissions (`permissions`):** Scoped to `contents: read` following the principle of least privilege, preventing the workflow's `GITHUB_TOKEN` from modifying repository contents or releases.
* **Runner (`runs-on`):** Uses `ubuntu-latest`, a clean, ephemeral GitHub-hosted Linux virtual machine provisioned per job execution.
* **Job (`terraform-check`):** Executes all steps sequentially within the same runner filesystem so initialized provider plugins (`.terraform/`) persist from `init` through `validate` and `plan`.
* **Steps (`steps`):**
  1. `actions/checkout@v4` clones the repository onto the runner.
  2. `hashicorp/setup-terraform@v3` installs the Terraform CLI binary.
  3. `terraform fmt -check -recursive` verifies canonical HCL formatting without modifying files.
  4. `terraform init -backend=false` downloads providers locally without connecting to a remote state backend.
  5. `terraform validate` checks syntax, block structure, and attribute types.
  6. `terraform plan -input=false -lock=false` computes an execution plan non-interactively without acquiring state locks.

### Why `terraform apply` Is Excluded from This Workflow
* **Prevents Unintended Infrastructure Changes:** Running `apply` automatically on every push or PR could destroy or modify live cloud resources before peer review.
* **Avoids State Contention & Race Conditions:** Concurrent PRs running `apply` would compete for remote state locks or overwrite in-flight changes.
* **No Cloud Write Credentials in CI:** Validation and planning require zero cloud write access; production `apply` stages belong in separate deployment workflows gated by **GitHub Protected Environments** and **manual approval gates**.

---

## Interview Preparation Notes

* **What is CI/CD for IaC?**
  Automated testing, validation, and controlled delivery of infrastructure definitions (such as Terraform) to detect formatting issues, syntax errors, and misconfigurations before real cloud infrastructure is provisioned or updated.
* **What is a GitHub Actions workflow?**
  A declarative YAML automation pipeline stored in `.github/workflows/` that defines event triggers (`on`), token permissions, runner environments, jobs, and sequential execution steps.
* **`push` vs `pull_request` triggers?**
  `push` runs after commits are pushed directly or merged into a branch, whereas `pull_request` runs when a PR is opened or updated to validate proposed changes against the target branch before merging.
* **Why run `fmt`, `validate`, and `plan` in CI?**
  `fmt -check` enforces consistent style across contributors; `validate` catches invalid syntax, missing arguments, and type mismatches; `plan` previews exact resource additions, updates, and deletions to catch logic flaws early.
* **What does `init -backend=false` do?**
  Initializes the working directory and downloads required provider plugins without configuring or authenticating against a remote state backend (such as AWS S3), allowing CI checks to run without cloud credentials.
* **Why avoid automatic `apply` on every pull request?**
  Unreviewed PR code could delete production resources, introduce configuration drift, incur unexpected cloud costs, or cause state lock conflicts across parallel pull requests.
* **What are workflow permissions and secrets?**
  `permissions` restrict the access scope of the temporary `GITHUB_TOKEN` (least privilege), while `secrets` store encrypted credentials (such as IAM Role ARNs or API tokens) injected securely as environment variables at runtime.
* **What is branch protection?**
  Repository rules enforced on critical branches like `main` that block direct pushes and require Pull Requests, code reviews, and passing CI status checks before code can be merged.

---

## Cost & Safety Summary
* **Zero Cloud Cost:** Uses only the `hashicorp/local` provider with `fmt`, `validate`, and `plan`—no AWS resources or cloud credentials are created or used.
* **Secret Hygiene:** State files (`*.tfstate`), `.terraform/` directories, and `*.tfvars` are excluded via `.gitignore` and never committed to version control.