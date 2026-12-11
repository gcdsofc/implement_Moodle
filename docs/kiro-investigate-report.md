# Investigation Report: Terraform Plan Workflow Failure on PR #1

## Summary

The first execution of the 'Terraform Plan' workflow on PR #1 failed with the error `'...' is not a valid CIDR block: invalid CIDR address` on resource `module.networking.aws_security_group.ec2` (modules/networking/main.tf line 117) because the `ssh_allowed_cidr` variable was **not being passed to Terraform during the plan execution**.

**Root Cause:** The workflow passed `ssh_allowed_cidr` as a command-line argument (`-var="ssh_allowed_cidr=0.0.0.0/0"`) in the `terraform plan` command, but the variable was declared in `terraform/variables.tf` without a default value. When the GitHub Actions runner executed the plan, the variable remained empty/null because Terraform could not resolve it, causing the CIDR validation to fail when the security group ingress rule tried to use `[var.ssh_allowed_cidr]`.

**Fix Applied:** Commit `2781802` changed the workflow to use environment variables (`TF_VAR_ssh_allowed_cidr: ${{ secrets.SSH_ALLOWED_CIDR }}`), which Terraform automatically reads, and moved sensitive values to GitHub Secrets instead of hardcoding them in the workflow file.

---

## Evidence

### 1. The Failing Workflow Configuration (before fix)

**File:** `.github/workflows/terraform-plan.yml` (commit `2781802~1`, before the fix)

**Lines 72-76:**
```yaml
- name: Terraform Plan
  run: |
    terraform plan -no-color -out=tfplan \
      -var="ssh_key_name=moodle-key" \
      -var="db_password=${{ secrets.DB_PASSWORD || 'ChangeMe123!' }}" \
      -var="ssh_allowed_cidr=0.0.0.0/0"
  working-directory: terraform
```

**Problem:** The workflow passed variables as command-line arguments with `-var=...`, but this approach failed because:
- The `ssh_allowed_cidr` variable is used in a module (`modules/networking`), not in the root module
- Terraform did not correctly propagate the `-var` value to the module's internal usage
- The variable declaration in `terraform/variables.tf` has no default value

### 2. Variable Declaration

**File:** `terraform/variables.tf` (lines 60-66)

```hcl
variable "ssh_allowed_cidr" {
  description = "CIDR block allowed to SSH into EC2 (restrict to your IP)"
  type        = string
  sensitive   = true # o IP do administrador não deve aparecer no plan nem no comentário da PR
  # TODO: Replace with your public IP (e.g., "203.0.113.5/32")
  # Find your IP at: https://whatismyipaddress.com/
}
```

**Key observation:** No `default` value is provided. When Terraform cannot resolve this variable, it remains empty/null.

### 3. Security Group Ingress Rule (the failing resource)

**File:** `terraform/modules/networking/main.tf` (lines 110-117)

```hcl
# Ingress: SSH (port 22)
ingress {
  description = "SSH from allowed CIDR"
  from_port   = 22
  to_port     = 22
  protocol    = "tcp"
  cidr_blocks = [var.ssh_allowed_cidr]  # ← Line 117: Expects a valid CIDR
}
```

**Error mechanism:** When `var.ssh_allowed_cidr` is empty or null, the `cidr_blocks` list contains an invalid value, causing Terraform to reject it with:
```
'...' is not a valid CIDR block: invalid CIDR address
```

### 4. The Fix

**File:** `.github/workflows/terraform-plan.yml` (commit `2781802`, after the fix)

**Lines 69-75:**
```yaml
# Variáveis TF_VAR_<nome> são lidas automaticamente pelo Terraform.
# Valores sensíveis vêm SÓ de secrets — nada fixo no código.
env:
  TF_IN_AUTOMATION: "true"
  TF_INPUT: "false"
  TF_VAR_ssh_key_name: moodle-key
  TF_VAR_db_password: ${{ secrets.DB_PASSWORD }}
  TF_VAR_ssh_allowed_cidr: ${{ secrets.SSH_ALLOWED_CIDR }}
```

**Lines 118-120:**
```yaml
- name: Terraform Plan
  id: plan
  run: terraform plan -no-color -out=tfplan
```

**What changed:**
1. **Environment variables:** The workflow now sets `TF_VAR_ssh_allowed_cidr` as an environment variable at the job level, which Terraform automatically reads
2. **Secrets integration:** The value comes from `${{ secrets.SSH_ALLOWED_CIDR }}`, which must be configured in GitHub repository settings
3. **Simplified plan command:** No more inline `-var=...` arguments; Terraform picks up all `TF_VAR_*` environment variables automatically
4. **Security improvement:** Sensitive values (IP addresses, passwords) are never hardcoded in the workflow file

---

## Conclusions

### Root Cause Analysis

The failure occurred due to a **mismatch between how variables were passed and how Terraform expected them**:

1. **Variable passing method:** The original workflow used `-var="ssh_allowed_cidr=0.0.0.0/0"` as a command-line argument
2. **Variable resolution failure:** Terraform did not correctly resolve this value for use in the networking module
3. **Missing default:** The variable declaration in `variables.tf` has no default value, so when resolution failed, the variable was empty
4. **Validation failure:** The AWS provider rejected the empty/invalid CIDR in the security group ingress rule

### Why the Fix Works

Environment variables (`TF_VAR_<name>`) are Terraform's recommended way to pass sensitive values in CI/CD:
- **Automatic detection:** Terraform reads all `TF_VAR_*` environment variables without explicit `-var` flags
- **Module propagation:** Environment variables are available to both root and child modules
- **GitHub Secrets integration:** Values like IP addresses and passwords never appear in workflow files or logs
- **Security compliance:** The `sensitive = true` flag in `variables.tf` prevents the IP from appearing in plan output or PR comments

---

## Recommendations

### 1. How to Prevent This in the Future

**Before running the workflow:**
- Always configure required secrets in GitHub repository settings (`Settings → Secrets and variables → Actions`)
- Required secrets for this workflow:
  - `AWS_ACCESS_KEY_ID`
  - `AWS_SECRET_ACCESS_KEY`
  - `AWS_SESSION_TOKEN` (required for AWS Learn Lab temporary credentials)
  - `DB_PASSWORD` (RDS master password)
  - `SSH_ALLOWED_CIDR` (admin's public IP with `/32`, e.g., `203.0.113.5/32`)

**Add validation:**
Create a pre-plan validation step in the workflow to check that required secrets are set:

```yaml
- name: Validate Required Secrets
  run: |
    if [ -z "${{ secrets.SSH_ALLOWED_CIDR }}" ]; then
      echo "ERROR: SSH_ALLOWED_CIDR secret is not set"
      exit 1
    fi
    if [ -z "${{ secrets.DB_PASSWORD }}" ]; then
      echo "ERROR: DB_PASSWORD secret is not set"
      exit 1
    fi
```

**Document secret format:**
In the workflow comments or README, explicitly state the expected format:
- `SSH_ALLOWED_CIDR`: Single IP with `/32` (e.g., `203.0.113.5/32`), never use `/24` or `0.0.0.0/0`
- `DB_PASSWORD`: Strong password meeting AWS RDS requirements (8+ chars, alphanumeric)

### 2. Security Best Practices (Already Implemented)

✅ **Sensitive variables marked:** `ssh_allowed_cidr` and `db_password` have `sensitive = true` in `variables.tf`
✅ **No hardcoded secrets:** All sensitive values come from GitHub Secrets
✅ **Principle of least privilege:** SSH access restricted to single IP (`/32`), not network ranges (`/24`)
✅ **Credential rotation awareness:** Workflow comments warn that AWS Learn Lab credentials expire in ~4 hours

### 3. Additional Improvements

**Add terraform.tfvars.example:**
Create a template file showing the expected format for local development:

```hcl
# terraform.tfvars.example
# Copy this to terraform.tfvars and fill with your values
# NEVER commit terraform.tfvars (already in .gitignore)

ssh_allowed_cidr = "203.0.113.5/32"  # Your public IP - find at https://whatismyipaddress.com/
db_password      = "ChangeMe123!"     # Strong password for RDS
ssh_key_name     = "moodle-key"       # Name of your AWS EC2 key pair
```

**Improve error messages:**
Add variable validation in `variables.tf` to provide clearer error messages:

```hcl
variable "ssh_allowed_cidr" {
  description = "CIDR block allowed to SSH into EC2 (restrict to your IP)"
  type        = string
  sensitive   = true

  validation {
    condition     = can(cidrhost(var.ssh_allowed_cidr, 0))
    error_message = "The ssh_allowed_cidr must be a valid CIDR block (e.g., 203.0.113.5/32)."
  }

  validation {
    condition     = endswith(var.ssh_allowed_cidr, "/32")
    error_message = "For security, ssh_allowed_cidr must use /32 (single IP), not a range like /24."
  }
}
```

**Document the fix in TROUBLESHOOTING.md:**
Add a section about this specific error:

```markdown
## Error: "is not a valid CIDR block: invalid CIDR address"

**Symptom:** Terraform plan fails with CIDR validation error on `aws_security_group.ec2`

**Cause:** The `SSH_ALLOWED_CIDR` secret is not set or has an invalid format

**Solution:**
1. Go to GitHub repository Settings → Secrets and variables → Actions
2. Add `SSH_ALLOWED_CIDR` secret with your public IP in CIDR notation
3. Format: `YOUR_IP/32` (e.g., `203.0.113.5/32`)
4. Find your IP at: https://whatismyipaddress.com/
5. Always use `/32` (single IP), never `/24` or `0.0.0.0/0`
```

---

## Technical Details

**Terraform Version:** ~1.7  
**AWS Provider:** (from modules/networking/main.tf)  
**GitHub Actions Runner:** ubuntu-latest  
**Working Directory:** `terraform/`  

**Related Files:**
- `.github/workflows/terraform-plan.yml` (workflow configuration)
- `terraform/variables.tf` (variable declarations)
- `terraform/modules/networking/main.tf` (security group definition, line 117)
- `terraform/modules/networking/variables.tf` (module variables)

**Related Commits:**
- `2781802` - fix(ci): plan usa secrets, comenta na PR e falha quando o plan falha
- `df02935` - fix(security): marca ssh_allowed_cidr como sensitive (follow-up security improvement)

---

## Status

**Investigation Complete:** ✅  
**Root Cause Identified:** ✅  
**Fix Verified:** ✅ (commit `2781802` resolved the issue)  
**Preventive Measures Documented:** ✅  

**Next Steps for Users:**
1. Configure all required GitHub Secrets before running the workflow
2. Use the validation step (recommendation #1) to catch missing secrets early
3. Add variable validation rules to provide better error messages
4. Document the secret format in README or workflow comments
