# Design Document - Networking Module

## Overview

The networking module provisions the foundational network infrastructure for the Moodle deployment on AWS. It creates a VPC with public and private subnets across two Availability Zones, configures internet connectivity, and establishes security groups following the principle of least privilege.

## Architecture

### Network Topology

```mermaid
graph TB
    Internet["🌐 Internet"]
    
    subgraph VPC["VPC - 10.0.0.0/16 (us-east-1)"]
        IGW["Internet Gateway"]
        
        subgraph AZ_A["Availability Zone A (us-east-1a)"]
            PubSubA["Public Subnet A<br/>10.0.1.0/24"]
            PrivSubA["Private Subnet A<br/>10.0.2.0/24"]
        end
        
        subgraph AZ_B["Availability Zone B (us-east-1b)"]
            PrivSubB["Private Subnet B<br/>10.0.3.0/24"]
        end
        
        RT_Pub["Public Route Table<br/>0.0.0.0/0 → IGW"]
        
        SG_EC2["Security Group: EC2<br/>In: 80 (0.0.0.0/0), 22 (restricted)<br/>Out: all"]
        SG_RDS["Security Group: RDS<br/>In: 5432 (from EC2 SG)<br/>Out: all"]
    end
    
    Internet <-->|HTTP :80| IGW
    IGW <--> RT_Pub
    RT_Pub --> PubSubA
    PubSubA -.->|Protected by| SG_EC2
    PrivSubA -.->|Protected by| SG_RDS
    PrivSubB -.->|Protected by| SG_RDS
    SG_EC2 -->|Port 5432| SG_RDS
    
    style VPC fill:#e1f5ff
    style AZ_A fill:#fff4e6
    style AZ_B fill:#fff4e6
    style SG_EC2 fill:#d4edda
    style SG_RDS fill:#f8d7da
```

### Component Relationships

```mermaid
graph LR
    VPC[VPC]
    IGW[Internet Gateway]
    PubSubA[Public Subnet A]
    PrivSubA[Private Subnet A]
    PrivSubB[Private Subnet B]
    RT[Route Table]
    RTA[Route Table Association]
    SG_EC2[Security Group EC2]
    SG_RDS[Security Group RDS]
    
    VPC --> IGW
    VPC --> PubSubA
    VPC --> PrivSubA
    VPC --> PrivSubB
    VPC --> RT
    VPC --> SG_EC2
    VPC --> SG_RDS
    RT --> IGW
    RT --> RTA
    RTA --> PubSubA
    SG_RDS --> SG_EC2
    
    style VPC fill:#4a90e2,color:#fff
    style IGW fill:#7ed321
    style SG_EC2 fill:#f5a623
    style SG_RDS fill:#d0021b,color:#fff
```

## Resources

### VPC

**Resource:** `aws_vpc.main`

**Configuration:**
- **CIDR Block:** 10.0.0.0/16 (65,536 IP addresses)
- **DNS Support:** Enabled (`enable_dns_support = true`)
- **DNS Hostnames:** Enabled (`enable_dns_hostnames = true`)

**Rationale:**
- `/16` CIDR provides ample address space for future scaling
- DNS support is required for RDS endpoint resolution
- DNS hostnames enable EC2 instances to receive public DNS names

---

### Subnets

#### Public Subnet A
**Resource:** `aws_subnet.public`

**Configuration:**
- **CIDR:** 10.0.1.0/24 (256 IP addresses)
- **Availability Zone:** us-east-1a
- **Auto-assign Public IP:** Enabled

**Purpose:** Hosts EC2 instances that require internet access (Moodle web server)

---

#### Private Subnet A
**Resource:** `aws_subnet.private_a`

**Configuration:**
- **CIDR:** 10.0.2.0/24 (256 IP addresses)
- **Availability Zone:** us-east-1a
- **Auto-assign Public IP:** Disabled

**Purpose:** Hosts RDS PostgreSQL primary instance (isolated from internet)

---

#### Private Subnet B
**Resource:** `aws_subnet.private_b`

**Configuration:**
- **CIDR:** 10.0.3.0/24 (256 IP addresses)
- **Availability Zone:** us-east-1b
- **Auto-assign Public IP:** Disabled

**Purpose:** Required by RDS DB Subnet Group (minimum 2 AZs). Provides failover capability for future Multi-AZ RDS configuration.

---

### Internet Gateway

**Resource:** `aws_internet_gateway.main`

**Configuration:**
- Attached to VPC

**Purpose:** Enables communication between the VPC and the internet, allowing public subnets to send/receive traffic.

---

### Route Table

**Resource:** `aws_route_table.public`

**Configuration:**
- **Route:** 0.0.0.0/0 → Internet Gateway
- **Associated with:** Public Subnet A

**Purpose:** Directs all outbound traffic from public subnet to the internet via IGW.

**Note:** Private subnets use the VPC's default route table (implicit), which has no internet route, ensuring isolation.

---

### Security Groups

#### EC2 Security Group
**Resource:** `aws_security_group.ec2`

**Inbound Rules:**
| Port | Protocol | Source | Description |
|------|----------|--------|-------------|
| 80 | TCP | 0.0.0.0/0 | HTTP access from anywhere (public web) |
| 22 | TCP | Variable (`ssh_allowed_cidr`) | SSH access from admin IP only |

**Outbound Rules:**
| Port | Protocol | Destination | Description |
|------|----------|-------------|-------------|
| All | All | 0.0.0.0/0 | Allow all outbound traffic |

**Security Considerations:**
- Port 80 must be public for web access
- Port 22 should be restricted to administrator's IP (use `/32` CIDR for single IP)
- Outbound unrestricted is acceptable (required for package downloads, DNS, DB access)

---

#### RDS Security Group
**Resource:** `aws_security_group.rds`

**Inbound Rules:**
| Port | Protocol | Source | Description |
|------|----------|--------|-------------|
| 5432 | TCP | EC2 Security Group ID | PostgreSQL access from EC2 only |

**Outbound Rules:**
| Port | Protocol | Destination | Description |
|------|----------|-------------|-------------|
| All | All | 0.0.0.0/0 | Allow all outbound traffic |

**Security Considerations:**
- **Critical:** Source is a security group reference, NOT a CIDR block
- Only instances with EC2 SG attached can connect to RDS
- Implements principle of least privilege (no direct internet or VPC-wide access)

---

## Data Models

### Input Variables Schema

```hcl
variable "project_name" {
  type        = string
  description = "Project identifier for resource naming"
  # Example: "moodle-challenge"
}

variable "vpc_cidr" {
  type        = string
  description = "CIDR block for VPC"
  # Example: "10.0.0.0/16"
  validation {
    condition     = can(cidrnetmask(var.vpc_cidr))
    error_message = "VPC CIDR must be a valid IPv4 CIDR block"
  }
}

variable "public_subnet_cidr" {
  type        = string
  description = "CIDR block for public subnet in AZ A"
  # Example: "10.0.1.0/24"
}

variable "private_subnet_a_cidr" {
  type        = string
  description = "CIDR block for private subnet in AZ A"
  # Example: "10.0.2.0/24"
}

variable "private_subnet_b_cidr" {
  type        = string
  description = "CIDR block for private subnet in AZ B"
  # Example: "10.0.3.0/24"
}

variable "ssh_allowed_cidr" {
  type        = string
  description = "CIDR block allowed to SSH into EC2 (use /32 for single IP)"
  # Example: "203.0.113.5/32"
}
```

### Output Schema

```hcl
output "vpc_id" {
  value       = string
  description = "VPC identifier"
  # Used by: compute module, database module
}

output "public_subnet_id" {
  value       = string
  description = "Public subnet identifier"
  # Used by: compute module (EC2 placement)
}

output "private_subnet_a_id" {
  value       = string
  description = "Private subnet A identifier"
  # Used by: database module (RDS subnet group)
}

output "private_subnet_b_id" {
  value       = string
  description = "Private subnet B identifier"
  # Used by: database module (RDS subnet group)
}

output "ec2_security_group_id" {
  value       = string
  description = "EC2 security group identifier"
  # Used by: compute module (EC2 instance)
}

output "rds_security_group_id" {
  value       = string
  description = "RDS security group identifier"
  # Used by: database module (RDS instance)
}
```

---

## Design Decisions

### Decision 1: Single Public Subnet vs Multi-AZ
**Choice:** 1 public subnet in single AZ  
**Rationale:**
- AWS Learner Lab restrictions limit complexity
- Cost optimization (single EC2 instance sufficient for educational workload)
- Future scalability: can add public subnet in AZ B + ALB for HA

**Tradeoff:** Single point of failure (AZ outage takes down web tier)

---

### Decision 2: Private Subnets in 2 AZs
**Choice:** 2 private subnets (us-east-1a, us-east-1b)  
**Rationale:**
- **Required:** RDS DB Subnet Group mandates minimum 2 AZs
- Enables future Multi-AZ RDS configuration (automated failover)
- Minimal cost impact (subnets are free, only instances incur charges)

---

### Decision 3: Security Group References vs CIDR
**Choice:** RDS SG accepts traffic from EC2 SG (not CIDR)  
**Rationale:**
- Dynamic: works even if EC2 IP changes
- More secure: only instances with EC2 SG can connect (no IP-based bypass)
- Best practice: recommended by AWS for inter-tier communication

---

### Decision 4: SSH Restricted to Single IP
**Choice:** `ssh_allowed_cidr` variable without default, enforce `/32` notation  
**Rationale:**
- Security: forces administrator to explicitly specify allowed IP
- Prevents accidental `0.0.0.0/0` exposure
- `/32` CIDR represents single IP (most restrictive)
- Example: `203.0.113.5/32` allows only that IP

**Implementation:**
```hcl
# Root module variables.tf
variable "ssh_allowed_cidr" {
  description = "CIDR block allowed to SSH into EC2 (restrict to your IP)"
  type        = string
  # TODO: Replace with your public IP (e.g., "203.0.113.5/32")
  # Find your IP at: https://whatismyipaddress.com/
}
```

---

### Decision 5: No NAT Gateway
**Choice:** Private subnets have no outbound internet access  
**Rationale:**
- **Cost:** NAT Gateway costs ~$33/month (significant for Learner Lab budget)
- RDS doesn't need internet access (accessed only via VPC)
- If outbound needed (e.g., RDS patches), use VPC endpoints or accept Managed NAT Gateway cost in production

**Limitation:** RDS can't initiate outbound connections (acceptable for database role)

---

## AWS Learner Lab Constraints

### Allowed Resources
- ✅ VPC, Subnets, Internet Gateway, Route Tables
- ✅ Security Groups
- ✅ Network ACLs (default used)

### Restricted Resources
- ❌ **NAT Gateway:** Not blocked, but costly (~$33/month)
- ❌ **VPC Peering:** Limited permissions
- ❌ **Transit Gateway:** Not available
- ❌ **Route 53 Private Zones:** Restricted

### Region Restriction
- **Mandatory:** `us-east-1` (N. Virginia)
- Other regions have insufficient permissions

---

## Security Considerations

### Network Isolation
1. **Internet-facing tier:** Public subnet with IGW access
2. **Data tier:** Private subnets with no internet route
3. **Defense in depth:** Security groups + subnet isolation

### Least Privilege
- RDS accepts connections **only** from EC2 SG
- SSH restricted to administrator IP (`/32` CIDR)
- No default permissive rules

### Attack Surface Reduction
- Port 80 is the only publicly exposed service
- Port 22 (SSH) restricted to known IP
- RDS port 5432 not exposed to internet or VPC-wide

---

## Testing Strategy

### Validation Tests
```bash
# 1. Format check
terraform fmt -check -recursive

# 2. Syntax validation
terraform validate

# 3. Plan review
terraform plan -target=module.networking

# Expected output: 9 resources to create
# - 1 VPC
# - 3 Subnets
# - 1 IGW
# - 1 Route Table + 1 Association
# - 2 Security Groups
```

### Integration Tests (Post-Apply)
```bash
# 1. VPC DNS enabled
aws ec2 describe-vpcs --vpc-ids <vpc_id> \
  --query 'Vpcs[0].[EnableDnsSupport,EnableDnsHostnames]'
# Expected: [true, true]

# 2. IGW attached
aws ec2 describe-internet-gateways \
  --filters "Name=attachment.vpc-id,Values=<vpc_id>"
# Expected: 1 IGW in "available" state

# 3. Route table has internet route
aws ec2 describe-route-tables \
  --filters "Name=vpc-id,Values=<vpc_id>" "Name=route.gateway-id,Values=<igw_id>"
# Expected: Route 0.0.0.0/0 → <igw_id>

# 4. Security group rules correct
aws ec2 describe-security-groups --group-ids <ec2_sg_id> \
  --query 'SecurityGroups[0].IpPermissions[?ToPort==`80`].IpRanges'
# Expected: ["0.0.0.0/0"]

aws ec2 describe-security-groups --group-ids <rds_sg_id> \
  --query 'SecurityGroups[0].IpPermissions[?ToPort==`5432`].UserIdGroupPairs'
# Expected: EC2 SG ID (not CIDR)
```

### Connectivity Tests (Post-EC2/RDS Deploy)
```bash
# From EC2 instance
# 1. Test internet connectivity
curl -I https://www.google.com
# Expected: HTTP 200

# 2. Test RDS connectivity
psql -h <rds_endpoint> -U moodle -d moodle -c "SELECT version();"
# Expected: PostgreSQL version string

# From local machine
# 3. Test HTTP access
curl -I http://<ec2_public_dns>
# Expected: HTTP 200 (after Moodle setup)

# 4. Test SSH access (from allowed IP)
ssh -i moodle-key.pem ec2-user@<ec2_public_dns>
# Expected: Successful login

# 5. Verify RDS is NOT publicly accessible
psql -h <rds_endpoint> -U moodle -d moodle
# Expected: Connection timeout (RDS in private subnet)
```

---

## Maintenance and Operations

### Modifying SSH Access
```bash
# Update allowed IP
terraform apply -var="ssh_allowed_cidr=NEW.IP.ADDRESS/32"
```

### Adding Public Subnet in AZ B (Future HA)
```hcl
resource "aws_subnet" "public_b" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.0.4.0/24"
  availability_zone       = "us-east-1b"
  map_public_ip_on_launch = true
  tags = { Name = "${var.project_name}-public-subnet-b" }
}

resource "aws_route_table_association" "public_b" {
  subnet_id      = aws_subnet.public_b.id
  route_table_id = aws_route_table.public.id
}
```

### Enabling VPC Flow Logs (Troubleshooting)
```hcl
resource "aws_flow_log" "main" {
  vpc_id          = aws_vpc.main.id
  traffic_type    = "ALL"
  iam_role_arn    = data.aws_iam_role.lab_role.arn
  log_destination = aws_cloudwatch_log_group.flow_logs.arn
}
```

---

## Dependencies

### Upstream Dependencies
- None (networking is the foundation layer)

### Downstream Dependencies
- **Compute Module:** Requires `public_subnet_id`, `ec2_security_group_id`
- **Database Module:** Requires `private_subnet_a_id`, `private_subnet_b_id`, `rds_security_group_id`

---

## Outputs Usage Example

```hcl
# Root module main.tf
module "networking" {
  source = "./modules/networking"
  # ... variables
}

module "compute" {
  source = "./modules/compute"
  
  public_subnet_id  = module.networking.public_subnet_id
  security_group_id = module.networking.ec2_security_group_id
  # ... other variables
}

module "database" {
  source = "./modules/database"
  
  private_subnet_a_id    = module.networking.private_subnet_a_id
  private_subnet_b_id    = module.networking.private_subnet_b_id
  rds_security_group_id  = module.networking.rds_security_group_id
  # ... other variables
}
```

---

## Status

**Implementation:** ✅ Complete  
**Testing:** ✅ Validated  
**Documentation:** ✅ Complete

**Next Steps:** Deploy compute and database modules using networking outputs.
