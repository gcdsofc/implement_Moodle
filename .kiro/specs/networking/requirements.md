# Requirements Document

## Introduction

This specification documents the networking infrastructure module for the Moodle deployment on AWS using Terraform. The module creates a secure, multi-availability zone network architecture that isolates the application tier (EC2) from the database tier (RDS) while providing public internet access to the Moodle application.

The networking module is designed to operate within the constraints of AWS Learner Lab, which restricts deployments to the us-east-1 region and prohibits IAM resource creation. The module provides the foundational network components required by the compute and database modules.

## Glossary

- **VPC (Virtual Private Cloud)**: An isolated virtual network within AWS where resources are deployed
- **CIDR Block**: Classless Inter-Domain Routing notation defining an IP address range
- **Subnet**: A logical subdivision of an IP network within a VPC
- **Availability Zone (AZ)**: An isolated data center within an AWS region (e.g., us-east-1a, us-east-1b)
- **Internet Gateway**: AWS resource that enables communication between VPC resources and the internet
- **Route Table**: A set of rules determining where network traffic is directed
- **Security Group**: A virtual firewall controlling inbound and outbound traffic for AWS resources
- **EC2 Security Group**: Security group protecting the Moodle application server
- **RDS Security Group**: Security group protecting the PostgreSQL database
- **Admin IP**: The administrator's IP address allowed for SSH access
- **Networking Module**: The Terraform module responsible for creating VPC, subnets, and security groups
- **Compute Module**: The Terraform module that consumes networking outputs to deploy the EC2 instance
- **Database Module**: The Terraform module that consumes networking outputs to deploy the RDS instance

## Requirements

### Requirement 1: VPC Creation

**User Story:** As an infrastructure engineer, I need a dedicated VPC with DNS support so that the Moodle application can run in an isolated network environment with proper hostname resolution.

#### Acceptance Criteria

1.1 THE Networking Module SHALL create a VPC with CIDR block 10.0.0.0/16

1.2 THE Networking Module SHALL enable DNS hostnames for the VPC

1.3 THE Networking Module SHALL enable DNS support for the VPC

1.4 THE Networking Module SHALL tag the VPC with the project name

### Requirement 2: Public Subnets

**User Story:** As an infrastructure engineer, I need two public subnets in different availability zones so that the application tier can be accessed from the internet and support future load balancing requirements.

#### Acceptance Criteria

2.1 THE Networking Module SHALL create a public subnet in us-east-1a

2.2 THE Networking Module SHALL create a public subnet in us-east-1b

2.3 THE Networking Module SHALL enable automatic public IP assignment for instances launched in public subnets

2.4 THE Networking Module SHALL assign distinct CIDR blocks to each public subnet within the VPC CIDR range

### Requirement 3: Private Subnets

**User Story:** As an infrastructure engineer, I need two private subnets in different availability zones so that the database tier can be isolated from direct internet access while meeting RDS subnet group requirements.

#### Acceptance Criteria

3.1 THE Networking Module SHALL create a private subnet in us-east-1a

3.2 THE Networking Module SHALL create a private subnet in us-east-1b

3.3 THE Networking Module SHALL NOT enable automatic public IP assignment for instances in private subnets

3.4 THE Networking Module SHALL assign distinct CIDR blocks to each private subnet within the VPC CIDR range

### Requirement 4: Internet Connectivity

**User Story:** As an infrastructure engineer, I need an internet gateway and routing configuration so that resources in public subnets can communicate with the internet.

#### Acceptance Criteria

4.1 THE Networking Module SHALL create an internet gateway attached to the VPC

4.2 THE Networking Module SHALL create a public route table with a default route (0.0.0.0/0) to the internet gateway

4.3 THE Networking Module SHALL associate both public subnets with the public route table

4.4 THE Networking Module SHALL NOT create a route table for private subnets

### Requirement 5: EC2 Security Group Configuration

**User Story:** As an infrastructure engineer, I need a security group for the EC2 instance that allows public HTTP access and restricted SSH access so that users can access Moodle while administrative access remains secure.

#### Acceptance Criteria

5.1 THE Networking Module SHALL create a security group for EC2 instances

5.2 THE EC2 Security Group SHALL allow inbound TCP traffic on port 80 from any IP address (0.0.0.0/0)

5.3 THE EC2 Security Group SHALL allow inbound TCP traffic on port 22 only from the administrator's IP address

5.4 THE EC2 Security Group SHALL allow all outbound traffic

5.5 THE EC2 Security Group SHALL be associated with the VPC

### Requirement 6: RDS Security Group Configuration

**User Story:** As an infrastructure engineer, I need a security group for the RDS instance that allows PostgreSQL connections only from the EC2 security group so that the database is isolated and accessible only by the application server.

#### Acceptance Criteria

6.1 THE Networking Module SHALL create a security group for RDS instances

6.2 THE RDS Security Group SHALL allow inbound TCP traffic on port 5432 only from resources associated with the EC2 Security Group

6.3 THE RDS Security Group SHALL NOT allow inbound traffic from any IP address or CIDR block

6.4 THE RDS Security Group SHALL allow all outbound traffic

6.5 THE RDS Security Group SHALL be associated with the VPC

### Requirement 7: Module Outputs for Compute Integration

**User Story:** As a compute module consumer, I need networking identifiers so that I can deploy EC2 instances in the correct subnet with the correct security group.

#### Acceptance Criteria

7.1 THE Networking Module SHALL output the VPC ID

7.2 THE Networking Module SHALL output the public subnet ID in us-east-1a

7.3 THE Networking Module SHALL output the public subnet ID in us-east-1b

7.4 THE Networking Module SHALL output the EC2 security group ID

### Requirement 8: Module Outputs for Database Integration

**User Story:** As a database module consumer, I need networking identifiers so that I can deploy RDS instances in private subnets with the correct security group.

#### Acceptance Criteria

8.1 THE Networking Module SHALL output both private subnet IDs (us-east-1a and us-east-1b)

8.2 THE Networking Module SHALL output the RDS security group ID

### Requirement 9: AWS Learner Lab Constraints

**User Story:** As an infrastructure engineer working in AWS Learner Lab, I need the module to operate within lab restrictions so that the deployment succeeds without requiring unavailable permissions.

#### Acceptance Criteria

9.1 THE Networking Module SHALL deploy all resources exclusively in the us-east-1 region

9.2 THE Networking Module SHALL NOT create or reference IAM roles, policies, or users

9.3 THE Networking Module SHALL use only resource types available in AWS Learner Lab

### Requirement 10: Configuration Flexibility

**User Story:** As an infrastructure engineer, I need configurable CIDR blocks and security rules so that the module can be adapted to different network requirements without modifying the module code.

#### Acceptance Criteria

10.1 THE Networking Module SHALL accept VPC CIDR block as a variable

10.2 THE Networking Module SHALL accept public subnet CIDR blocks as variables

10.3 THE Networking Module SHALL accept private subnet CIDR blocks as variables

10.4 THE Networking Module SHALL accept the administrator's allowed SSH CIDR block as a sensitive variable

10.5 THE Networking Module SHALL accept a project name variable for resource tagging
