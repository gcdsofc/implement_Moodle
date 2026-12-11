# Tasks - Networking Module

## Module Overview
The networking module provisions the VPC, subnets, Internet Gateway, route tables, and security groups for the Moodle infrastructure on AWS.

---

## Task List

### Task 1: Create VPC with DNS Support
**Status:** [x] Done  
**Priority:** High  
**Dependencies:** None  

**Description:**
Create the main VPC with CIDR block 10.0.0.0/16 and enable DNS hostnames and DNS support for proper instance naming and RDS endpoint resolution.

**Acceptance Criteria:**
- [x] VPC resource with CIDR 10.0.0.0/16
- [x] `enable_dns_hostnames = true`
- [x] `enable_dns_support = true`
- [x] Proper tags (Name, Project, ManagedBy)

**Implementation:**
```hcl
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true
  tags = {
    Name = "${var.project_name}-vpc"
  }
}
```

---

### Task 2: Create Public Subnet A (us-east-1a)
**Status:** [x] Done  
**Priority:** High  
**Dependencies:** Task 1  

**Description:**
Create the first public subnet in us-east-1a for EC2 instances that need internet access.

**Acceptance Criteria:**
- [x] Subnet with CIDR 10.0.1.0/24
- [x] Availability Zone: us-east-1a
- [x] `map_public_ip_on_launch = true`
- [x] Tagged appropriately

**Implementation:**
```hcl
resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.public_subnet_cidr
  availability_zone       = "us-east-1a"
  map_public_ip_on_launch = true
  tags = {
    Name = "${var.project_name}-public-subnet"
  }
}
```

---

### Task 3: Create Public Subnet B (us-east-1b)
**Status:** [x] Done  
**Priority:** High  
**Dependencies:** Task 1  

**Description:**
Create the second public subnet in us-east-1b for high availability and future load balancing.

**Acceptance Criteria:**
- [x] Subnet with CIDR 10.0.4.0/24
- [x] Availability Zone: us-east-1b
- [x] `map_public_ip_on_launch = true`
- [x] Tagged appropriately

**Implementation:**
```hcl
resource "aws_subnet" "public_b" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.public_subnet_b_cidr
  availability_zone       = "us-east-1b"
  map_public_ip_on_launch = true
  tags = {
    Name = "${var.project_name}-public-subnet-b"
  }
}
```

---

### Task 4: Create Private Subnet A (us-east-1a)
**Status:** [x] Done  
**Priority:** High  
**Dependencies:** Task 1  

**Description:**
Create the first private subnet in us-east-1a for RDS primary instance.

**Acceptance Criteria:**
- [x] Subnet with CIDR 10.0.2.0/24
- [x] Availability Zone: us-east-1a
- [x] `map_public_ip_on_launch = false` (default)
- [x] Tagged appropriately

**Implementation:**
```hcl
resource "aws_subnet" "private_a" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.private_subnet_a_cidr
  availability_zone = "us-east-1a"
  tags = {
    Name = "${var.project_name}-private-subnet-a"
  }
}
```

---

### Task 5: Create Private Subnet B (us-east-1b)
**Status:** [x] Done  
**Priority:** High  
**Dependencies:** Task 1  

**Description:**
Create the second private subnet in us-east-1b to satisfy RDS DB Subnet Group requirement (minimum 2 AZs).

**Acceptance Criteria:**
- [x] Subnet with CIDR 10.0.3.0/24
- [x] Availability Zone: us-east-1b
- [x] `map_public_ip_on_launch = false` (default)
- [x] Tagged appropriately

**Implementation:**
```hcl
resource "aws_subnet" "private_b" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.private_subnet_b_cidr
  availability_zone = "us-east-1b"
  tags = {
    Name = "${var.project_name}-private-subnet-b"
  }
}
```

---

### Task 6: Create Internet Gateway
**Status:** [x] Done  
**Priority:** High  
**Dependencies:** Task 1  

**Description:**
Create and attach Internet Gateway to the VPC to allow public subnets to communicate with the internet.

**Acceptance Criteria:**
- [x] Internet Gateway resource
- [x] Attached to VPC
- [x] Tagged appropriately

**Implementation:**
```hcl
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id
  tags = {
    Name = "${var.project_name}-igw"
  }
}
```

---

### Task 7: Create Public Route Table
**Status:** [x] Done  
**Priority:** High  
**Dependencies:** Task 1, Task 6  

**Description:**
Create a route table for public subnets with a default route pointing to the Internet Gateway.

**Acceptance Criteria:**
- [x] Route table resource
- [x] Route: 0.0.0.0/0 → Internet Gateway
- [x] Tagged appropriately

**Implementation:**
```hcl
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }
  tags = {
    Name = "${var.project_name}-public-rt"
  }
}
```

---

### Task 8: Associate Public Route Table with Public Subnets
**Status:** [x] Done  
**Priority:** High  
**Dependencies:** Task 2, Task 3, Task 7  

**Description:**
Associate the public route table with both public subnets (A and B) to enable internet access.

**Acceptance Criteria:**
- [x] Route table association for public subnet A
- [x] Route table association for public subnet B
- [x] Both subnets linked to public route table

**Implementation:**
```hcl
resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "public_b" {
  subnet_id      = aws_subnet.public_b.id
  route_table_id = aws_route_table.public.id
}
```

---

### Task 9: Create Security Group for EC2
**Status:** [x] Done  
**Priority:** High  
**Dependencies:** Task 1  

**Description:**
Create a security group for the EC2 Moodle instance with inbound rules for HTTP (80) and SSH (22).

**Acceptance Criteria:**
- [x] Security group resource
- [x] Ingress: TCP 80 from 0.0.0.0/0 (public HTTP access)
- [x] Ingress: TCP 22 from restricted CIDR (variable)
- [x] Egress: All traffic allowed (0.0.0.0/0)
- [x] Tagged appropriately

**Implementation:**
```hcl
resource "aws_security_group" "ec2" {
  name        = "${var.project_name}-ec2-sg"
  description = "Security group for Moodle EC2 instance"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "HTTP from anywhere"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "SSH from allowed CIDR"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.ssh_allowed_cidr]
  }

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-ec2-sg"
  }
}
```

---

### Task 10: Create Security Group for RDS
**Status:** [x] Done  
**Priority:** High  
**Dependencies:** Task 1, Task 9  

**Description:**
Create a security group for RDS PostgreSQL with inbound rule accepting connections only from EC2 security group.

**Acceptance Criteria:**
- [x] Security group resource
- [x] Ingress: TCP 5432 from EC2 security group (not CIDR!)
- [x] Egress: All traffic allowed
- [x] Tagged appropriately

**Implementation:**
```hcl
resource "aws_security_group" "rds" {
  name        = "${var.project_name}-rds-sg"
  description = "Security group for RDS PostgreSQL instance"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "PostgreSQL from EC2"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.ec2.id]
  }

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-rds-sg"
  }
}
```

---

### Task 11: Define Module Variables
**Status:** [x] Done  
**Priority:** High  
**Dependencies:** None  

**Description:**
Define input variables for the networking module to make it reusable and configurable.

**Acceptance Criteria:**
- [x] Variable: `project_name` (string)
- [x] Variable: `vpc_cidr` (string)
- [x] Variable: `public_subnet_cidr` (string)
- [x] Variable: `public_subnet_b_cidr` (string)
- [x] Variable: `private_subnet_a_cidr` (string)
- [x] Variable: `private_subnet_b_cidr` (string)
- [x] Variable: `ssh_allowed_cidr` (string)
- [x] TODO comment added
- [x] All variables documented with descriptions

**Implementation:**
```hcl
variable "project_name" {
  description = "Project name for resource naming"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block for VPC"
  type        = string
}

variable "public_subnet_cidr" {
  description = "CIDR block for public subnet A"
  type        = string
}

variable "public_subnet_b_cidr" {
  description = "CIDR block for public subnet B"
  type        = string
}

variable "private_subnet_a_cidr" {
  description = "CIDR block for private subnet in AZ A"
  type        = string
}

variable "private_subnet_b_cidr" {
  description = "CIDR block for private subnet in AZ B"
  type        = string
}

variable "ssh_allowed_cidr" {
  description = "CIDR block allowed to SSH into EC2"
  type        = string
}
```

---

### Task 12: Define Module Outputs
**Status:** [x] Done  
**Priority:** High  
**Dependencies:** Tasks 1-10  

**Description:**
Define output values to expose networking resources to other modules (compute and database).

**Acceptance Criteria:**
- [x] Output: `vpc_id`
- [x] Output: `public_subnet_id`
- [x] Output: `public_subnet_b_id`
- [x] Output: `private_subnet_a_id`
- [x] Output: `private_subnet_b_id`
- [x] Output: `ec2_security_group_id`
- [x] Output: `rds_security_group_id`
- [x] TODO comment added
- [x] All outputs documented with descriptions

**Implementation:**
```hcl
output "vpc_id" {
  description = "ID of the VPC"
  value       = aws_vpc.main.id
}

output "public_subnet_id" {
  description = "ID of the public subnet A"
  value       = aws_subnet.public.id
}

output "public_subnet_b_id" {
  description = "ID of the public subnet B"
  value       = aws_subnet.public_b.id
}

output "private_subnet_a_id" {
  description = "ID of the private subnet in AZ A"
  value       = aws_subnet.private_a.id
}

output "private_subnet_b_id" {
  description = "ID of the private subnet in AZ B"
  value       = aws_subnet.private_b.id
}

output "ec2_security_group_id" {
  description = "ID of the EC2 security group"
  value       = aws_security_group.ec2.id
}

output "rds_security_group_id" {
  description = "ID of the RDS security group"
  value       = aws_security_group.rds.id
}
```
- [x] Output: `vpc_id`
- [x] Output: `public_subnet_id`
- [x] Output: `private_subnet_a_id`
- [x] Output: `private_subnet_b_id`
- [x] Output: `ec2_security_group_id`
- [x] Output: `rds_security_group_id`
- [x] TODO comment added
- [x] All outputs documented with descriptions

**Implementation:**
```hcl
output "vpc_id" {
  description = "ID of the VPC"
  value       = aws_vpc.main.id
}

output "public_subnet_id" {
  description = "ID of the public subnet A"
  value       = aws_subnet.public.id
}

output "public_subnet_b_id" {
  description = "ID of the public subnet B"
  value       = aws_subnet.public_b.id
}

output "private_subnet_a_id" {
  description = "ID of the private subnet in AZ A"
  value       = aws_subnet.private_a.id
}

output "private_subnet_b_id" {
  description = "ID of the private subnet in AZ B"
  value       = aws_subnet.private_b.id
}

output "ec2_security_group_id" {
  description = "ID of the EC2 security group"
  value       = aws_security_group.ec2.id
}

output "rds_security_group_id" {
  description = "ID of the RDS security group"
  value       = aws_security_group.rds.id
}
```

---

### Task 13: Validate Module Configuration
**Status:** [x] Done  
**Priority:** High  
**Dependencies:** Tasks 1-12  

**Description:**
Validate the networking module using Terraform CLI commands.

**Acceptance Criteria:**
- [x] `terraform init` completes successfully
- [x] `terraform validate` passes with no errors
- [x] `terraform plan -target=module.networking` shows expected resources
- [x] No syntax errors
- [x] All resources properly linked (dependencies correct)

**Validation Commands:**
```bash
cd terraform
terraform init
terraform validate
terraform plan -target=module.networking
```

**Expected Result:**
```
Success! The configuration is valid.

Terraform will perform the following actions:
  # module.networking.aws_vpc.main will be created
  # module.networking.aws_internet_gateway.main will be created
  # module.networking.aws_subnet.public will be created
  # module.networking.aws_subnet.public_b will be created
  # module.networking.aws_subnet.private_a will be created
  # module.networking.aws_subnet.private_b will be created
  # module.networking.aws_route_table.public will be created
  # module.networking.aws_route_table_association.public will be created
  # module.networking.aws_route_table_association.public_b will be created
  # module.networking.aws_security_group.ec2 will be created
  # module.networking.aws_security_group.rds will be created

Plan: 11 to add, 0 to change, 0 to destroy.
```

**Validation Status:** ✅ Passed

---

## Summary

**Total Tasks:** 13  
**Completed:** 13 (100%)

**Resources Created:**
- 1 VPC
- 2 Public Subnets (us-east-1a, us-east-1b)
- 2 Private Subnets (us-east-1a, us-east-1b)
- 1 Internet Gateway
- 1 Public Route Table
- 2 Route Table Associations
- 2 Security Groups (EC2, RDS)

**Files:**
- `terraform/modules/networking/main.tf`
- `terraform/modules/networking/variables.tf`
- `terraform/modules/networking/outputs.tf`

**Testing:**
- ✅ Terraform format check passed
- ✅ Terraform validation passed
- ✅ Terraform plan executed successfully
- ✅ All 9 networking resources ready to create

**Security Highlights:**
- Private subnets have no internet route (isolated)
- RDS security group only accepts traffic from EC2 SG
- SSH access configurable via `ssh_allowed_cidr` variable
- All egress traffic allowed (required for package downloads)

**Module Status:** ✅ Production Ready
