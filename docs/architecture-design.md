# Design de Arquitetura — Moodle Docker AWS Challenge

## Visão Geral

A solução implementada provisiona uma infraestrutura completa na AWS para hospedar o Moodle 4.1+ utilizando Infrastructure as Code (Terraform). A arquitetura foi projetada para funcionar dentro das restrições do AWS Learn Lab, que não permite a criação de recursos IAM, Route 53, ACM ou CloudFront.

O Moodle é executado em uma instância EC2 (t3.micro) rodando Docker Compose, que orquestra um contêiner Moodle conectado a um banco de dados RDS PostgreSQL 15 (db.t3.micro) localizado em uma subnet privada. O acesso externo ao Moodle ocorre via HTTP (porta 80) através do DNS público da instância EC2.

A arquitetura segue o princípio do menor privilégio, isolando o banco de dados em subnets privadas e restringindo o acesso através de Security Groups configurados especificamente. A instância EC2 utiliza o IAM Instance Profile "LabInstanceProfile" pré-existente no AWS Learn Lab, referenciado via data source do Terraform, garantindo as permissões necessárias sem violar as restrições do ambiente educacional.

O provisionamento é totalmente automatizado através de três módulos Terraform (networking, compute e database), e a instalação do Moodle ocorre automaticamente durante o boot da EC2 através de um script user_data.sh que instala o Docker e o Docker Compose v2, clona este repositório e sobe o Moodle com o mesmo `docker/Dockerfile` usado no ambiente local.

## Diagrama de Arquitetura

```
┌─────────────────────────────────────────────────────────────────────┐
│                           INTERNET                                   │
└────────────────────────────┬────────────────────────────────────────┘
                             │ HTTP :80
                             │
┌────────────────────────────▼────────────────────────────────────────┐
│                      AWS REGION: us-east-1                           │
│                                                                       │
│  ┌─────────────────────────────────────────────────────────────┐   │
│  │  VPC: 10.0.0.0/16                                            │   │
│  │                                                               │   │
│  │  ┌────────────────┐                                          │   │
│  │  │ Internet       │                                          │   │
│  │  │ Gateway (IGW)  │                                          │   │
│  │  └───────┬────────┘                                          │   │
│  │          │                                                    │   │
│  │  ┌───────▼─────────────────────────────────────────────┐    │   │
│  │  │ Public Route Table                                   │    │   │
│  │  │ Route: 0.0.0.0/0 → IGW                              │    │   │
│  │  └──────────────────────────────────────────────────────┘    │   │
│  │                                                               │   │
│  │  ┌───────────────────────────────────────────────────────┐  │   │
│  │  │ Public Subnet B (us-east-1b): 10.0.4.0/24             │  │   │
│  │  │ (mesma Route Table pública; reserva p/ futuro ALB)    │  │   │
│  │  └───────────────────────────────────────────────────────┘  │   │
│  │                                                               │   │
│  │  ┌───────────────────────────────────────────────────────┐  │   │
│  │  │ Public Subnet A (us-east-1a): 10.0.1.0/24            │  │   │
│  │  │                                                        │  │   │
│  │  │  ┌──────────────────────────────────────────────┐    │  │   │
│  │  │  │ EC2 Instance: t3.micro (+2 GB swap)           │    │  │   │
│  │  │  │ Amazon Linux 2023                             │    │  │   │
│  │  │  │ Docker + Moodle 4.1                           │    │  │   │
│  │  │  │ Public IP: Auto-assigned                      │    │  │   │
│  │  │  │ IAM Profile: LabInstanceProfile (data source) │    │  │   │
│  │  │  │                                                │    │  │   │
│  │  │  │ Security Group:                               │    │  │   │
│  │  │  │  - Ingress: TCP 80 (0.0.0.0/0)               │    │  │   │
│  │  │  │  - Ingress: TCP 22 (restricted CIDR)         │    │  │   │
│  │  │  │  - Egress: All allowed                        │    │  │   │
│  │  │  └────────────────┬─────────────────────────────┘    │  │   │
│  │  └──────────────────┼─────────────────────────────────┬─┘  │   │
│  │                     │ PostgreSQL :5432                │    │   │
│  │                     │                                 │    │   │
│  │  ┌──────────────────▼─────────────────────────────────▼┐   │   │
│  │  │ Private Subnet A (us-east-1a): 10.0.2.0/24         │   │   │
│  │  │                                                     │   │   │
│  │  │  ┌───────────────────────────────────────────┐    │   │   │
│  │  │  │ RDS PostgreSQL 15                          │    │   │   │
│  │  │  │ Instance: db.t3.micro                      │    │   │   │
│  │  │  │ Storage: 20 GB gp2                         │    │   │   │
│  │  │  │ Multi-AZ: false                            │    │   │   │
│  │  │  │ Publicly Accessible: false                 │    │   │   │
│  │  │  │                                            │    │   │   │
│  │  │  │ Security Group:                            │    │   │   │
│  │  │  │  - Ingress: TCP 5432 (from EC2 SG only)   │    │   │   │
│  │  │  │  - Egress: All allowed                     │    │   │   │
│  │  │  └───────────────────────────────────────────┘    │   │   │
│  │  └────────────────────────────────────────────────────┘   │   │
│  │                                                            │   │
│  │  ┌────────────────────────────────────────────────────┐   │   │
│  │  │ Private Subnet B (us-east-1b): 10.0.3.0/24         │   │   │
│  │  │ (Required for RDS Subnet Group - 2 AZs minimum)    │   │   │
│  │  └────────────────────────────────────────────────────┘   │   │
│  │                                                            │   │
│  └────────────────────────────────────────────────────────────┘   │
│                                                                    │
└────────────────────────────────────────────────────────────────────┘

Legend:
  → : Network traffic flow
  ─ : VPC boundary
  ═ : Subnet boundary
```

**Fluxo de Dados:**
1. Usuário acessa o Moodle via HTTP na porta 80 do DNS público da EC2
2. Internet Gateway roteia o tráfego para a subnet pública
3. EC2 recebe a requisição HTTP e o contêiner Moodle processa
4. Moodle realiza queries no RDS PostgreSQL pela rede privada (porta 5432)
5. RDS responde ao Moodle através da conexão segura interna
6. EC2 retorna a página HTML ao usuário via Internet Gateway

## Decisões de Design

| Componente | Escolha | Justificativa |
|---|---|---|
| Tipo de instância EC2 | `t3.micro` | Exigido pelo enunciado da prova e o mais barato compatível com o Learn Lab (US$ 7,59/mês contra US$ 30,37 do t3.medium). Tem 2 vCPUs e 1 GB de RAM, suficiente para estudo com poucos usuários. Para o build da imagem PHP não estourar a memória, o `user_data.sh` cria 2 GB de swap. Em produção, um t3.medium (4 GB) seria mais adequado. |
| Engine do banco de dados | RDS PostgreSQL 15 | PostgreSQL 15 é a versão mais recente suportada pelo Moodle 4.1+ e é totalmente compatível com o ambiente Docker local que utiliza a imagem postgres:15. O RDS elimina a necessidade de gerenciar backups, patches e manutenção manualmente, além de oferecer alta disponibilidade. PostgreSQL é mais robusto que MySQL para operações concorrentes, que são comuns em sistemas LMS. |
| Classe da instância RDS | `db.t3.micro` | Para um ambiente educacional com carga limitada (menos de 50 usuários simultâneos), db.t3.micro oferece recursos suficientes (1 vCPU, 1 GB RAM) a um custo mínimo. O AWS Learn Lab possui créditos limitados, então usar classes maiores seria desperdício. Para produção, seria necessário db.t3.small ou superior. |
| AMI da EC2 | Amazon Linux 2023 | Amazon Linux 2023 é a AMI oficial mais recente da AWS, otimizada para EC2, com suporte estendido até 2028. Inclui o gerenciador de pacotes dnf (substituto do yum) que facilita a instalação do Docker. É mais segura e performática que Ubuntu ou outras distros para ambientes AWS. |
| Topologia de rede | 2 subnets públicas + 2 privadas (2 AZs) | A EC2 precisa estar em subnet pública para receber tráfego HTTP via Internet Gateway. O RDS fica em subnets privadas, sem rota para a internet. São 2 subnets de cada tipo em AZs diferentes (us-east-1a e us-east-1b): o `aws_db_subnet_group` exige no mínimo 2 AZs, e a segunda subnet pública deixa a rede pronta para um Application Load Balancer, que também exige 2 AZs. |
| Acesso IAM na EC2 | `LabInstanceProfile` via data source | O AWS Learn Lab proíbe a criação de recursos IAM (aws_iam_role, aws_iam_instance_profile, aws_iam_user). Por isso o instance profile `LabInstanceProfile`, que já existe na conta e carrega a role `LabRole`, é referenciado com `data "aws_iam_instance_profile"`. Tentar criar IAM resulta em AccessDenied no `terraform apply`. |
| Sem HTTPS/TLS | Apenas HTTP na porta 80 | O AWS Certificate Manager (ACM) e o CloudFront não estão disponíveis no AWS Learn Lab. Para ter HTTPS, seria necessário configurar certificado Let's Encrypt manualmente na EC2, o que foge do escopo educacional do desafio. O HTTP é suficiente para ambientes de estudo e testes. |
| Automatização com user_data | Script user_data.sh injetado via templatefile() | O script user_data.sh automatiza completamente a instalação do Docker, Docker Compose e a execução do Moodle no boot da instância, reaproveitando o mesmo `docker/Dockerfile` do ambiente local (um artefato, dois ambientes). Isso garante que a infraestrutura seja "imutável" e reproduzível. O uso de templatefile() permite passar variáveis sensíveis (credenciais do banco) dinamicamente do Terraform para o script sem hardcode. |
| Security Groups restritivos | Porta 5432 apenas do SG da EC2 | Seguindo o princípio do menor privilégio, o Security Group do RDS permite conexões na porta 5432 APENAS originadas do Security Group da EC2, não de CIDRs abertos. Isso impede acesso direto ao banco de dados de qualquer outra fonte, mesmo dentro da VPC. O SSH na EC2 pode ser restrito a um CIDR específico (IP do administrador) em vez de 0.0.0.0/0. |

## Componentes

### VPC

**Recurso:** `aws_vpc`  
**CIDR Block:** 10.0.0.0/16  
**Região:** us-east-1  
**Configuração:** `enable_dns_hostnames = true`, `enable_dns_support = true`

A VPC isola toda a infraestrutura do Moodle em uma rede virtual privada. O CIDR /16 oferece 65.536 endereços IP, mais que suficiente para escalar a solução futuramente. O DNS hostname habilitado é essencial para que a EC2 receba um DNS público acessível externamente e para que o RDS tenha um endpoint DNS resolúvel internamente.

### Subnets

**1. Public Subnet A (us-east-1a):**
- **CIDR:** 10.0.1.0/24 (256 IPs)
- **Tipo:** Pública (map_public_ip_on_launch = true)
- **Hospeda:** Instância EC2 com Moodle
- **Acesso:** Internet Gateway via Route Table pública

**2. Public Subnet B (us-east-1b):**
- **CIDR:** 10.0.4.0/24 (256 IPs)
- **Tipo:** Pública (map_public_ip_on_launch = true)
- **Hospeda:** Nada por enquanto (reservada para um futuro Load Balancer / Auto Scaling em 2 AZs)
- **Acesso:** Internet Gateway via a mesma Route Table pública

**3. Private Subnet A (us-east-1a):**
- **CIDR:** 10.0.2.0/24 (256 IPs)
- **Tipo:** Privada (sem rota para IGW)
- **Hospeda:** RDS PostgreSQL (instância primária)
- **Acesso:** Apenas interno (VPC)

**4. Private Subnet B (us-east-1b):**
- **CIDR:** 10.0.3.0/24 (256 IPs)
- **Tipo:** Privada (sem rota para IGW)
- **Hospeda:** Nada (requerida apenas para o DB Subnet Group)
- **Acesso:** Apenas interno (VPC)
- **Justificativa:** O recurso aws_db_subnet_group exige no mínimo 2 subnets em AZs diferentes para alta disponibilidade, mesmo que o RDS esteja configurado como single-AZ (multi_az = false).

### Internet Gateway e Route Table

**Internet Gateway:**  
Conecta a VPC à internet pública. Sem ele, a EC2 não conseguiria receber tráfego HTTP externo nem fazer download de pacotes (Docker, Docker Compose).

**Route Table Pública:**  
Contém uma rota padrão `0.0.0.0/0 → Internet Gateway`, direcionando todo o tráfego de saída da subnet pública para a internet. Associada às duas subnets públicas (A e B). As subnets privadas usam a Route Table padrão da VPC (implicit), que não tem rota para o IGW, garantindo isolamento.

### Security Group — EC2

**Recurso:** `aws_security_group` (ec2)  
**Regras de Ingress:**
- **HTTP (80/tcp):** 0.0.0.0/0 (acesso público ao Moodle)
- **SSH (22/tcp):** Variável `ssh_allowed_cidr` (sem valor padrão: obrigatoriamente o IP do administrador com /32, definido no `terraform.tfvars` ou no secret `SSH_ALLOWED_CIDR` do CI)

**Regras de Egress:**
- **All traffic:** 0.0.0.0/0 (permite download de pacotes, comunicação com RDS, etc.)

O Security Group funciona como firewall stateful da EC2. A porta 80 precisa estar aberta para o mundo porque o Moodle é uma aplicação web pública. A porta 22 deve ser restrita ao IP específico do administrador em produção (ex: "203.0.113.5/32").

### Security Group — RDS

**Recurso:** `aws_security_group` (rds)  
**Regras de Ingress:**
- **PostgreSQL (5432/tcp):** Origem = Security Group da EC2 (não CIDR!)

**Regras de Egress:**
- **All traffic:** 0.0.0.0/0

A regra crítica de segurança: o RDS APENAS aceita conexões na porta 5432 originadas de instâncias que possuem o Security Group da EC2 associado. Isso impede qualquer acesso direto ao banco de dados, mesmo de outras instâncias dentro da VPC. É uma camada adicional de proteção além do isolamento de subnet privada.

### Instância EC2

**Recurso:** `aws_instance`  
**Tipo:** t3.micro (2 vCPUs, 1 GB RAM + 2 GB de swap)  
**AMI:** Amazon Linux 2023 (latest, via data source)  
**Subnet:** Public Subnet A (us-east-1a)  
**Key Pair:** Referência a `aws_key_pair` criado pelo módulo compute  
**IAM Instance Profile:** `LabInstanceProfile` (referenciado via `data "aws_iam_instance_profile"`)  
**User Data:** Script `user_data.sh` injetado via `templatefile()` com variáveis do banco  
**Root Volume:** 30 GB gp3 (SSD)

**O que o user_data.sh faz:**
1. Cria 2 GB de swap (a t3.micro tem só 1 GB de RAM)
2. Instala Docker e Git (`dnf install docker git`)
3. Instala os plugins Docker Compose v2 e Buildx (comando `docker compose`)
4. Clona este repositório (`app_repo_url`, branch `app_repo_branch`) para usar o `docker/Dockerfile`
5. Cria o `.env` (permissão 600) com host, nome, usuário e senha do RDS, injetados via `templatefile()`
6. Cria um `docker-compose.yml` só com o serviço `moodle` (o banco é o RDS) e roda `docker compose up -d --build`, publicando a porta 80

A instância fica 100% configurada e com o Moodle rodando após aproximadamente 10-15 minutos do boot (o build da imagem na t3.micro é o passo mais lento). Na primeira visita, o instalador web do Moodle pede os dados do banco: use o endpoint do RDS (`terraform output rds_endpoint`, sem o `:5432`).

### RDS PostgreSQL

**Recurso:** `aws_db_instance`  
**Engine:** PostgreSQL 15 (`engine_version = "15"`: a AWS escolhe a versão minor mais recente)  
**Classe:** db.t3.micro (1 vCPU, 1 GB RAM)  
**Armazenamento:** 20 GB gp2 (SSD)  
**Multi-AZ:** false (single-AZ para reduzir custo no Learn Lab)  
**Publicly Accessible:** false (isolado na subnet privada)  
**DB Subnet Group:** Subnets privadas A e B (us-east-1a e us-east-1b)  
**Skip Final Snapshot:** true (não criar snapshot ao destruir, para facilitar testes)

O RDS é totalmente gerenciado pela AWS: backups automáticos, patches de segurança, monitoring. A configuração single-AZ é suficiente para ambientes educacionais. Em produção, seria recomendado `multi_az = true` para failover automático.

## Segurança

A solução implementa múltiplas camadas de segurança seguindo boas práticas AWS:

**1. Isolamento de Rede:**
- O banco de dados RDS está em subnet privada SEM rota para Internet Gateway e com `publicly_accessible = false`, impossibilitando acesso direto da internet.
- Apenas a EC2 (na subnet pública) consegue se comunicar com o RDS, e somente através da rede interna da VPC.

**2. Security Groups com Menor Privilégio:**
- O RDS aceita conexões na porta 5432 APENAS de instâncias com o Security Group da EC2 (source = security_group_id, não CIDR aberto).
- A EC2 expõe apenas as portas 80 (HTTP) e 22 (SSH), bloqueando qualquer outro tráfego de entrada.
- A porta 22 é restrita ao IP do administrador: `ssh_allowed_cidr` não tem valor padrão e recebe algo como `"203.0.113.5/32"`.

**3. Credenciais Sensíveis:**
- Senhas do banco de dados são passadas como variáveis Terraform marcadas com `sensitive = true`, impedindo que apareçam em logs.
- As credenciais são injetadas no user_data.sh via `templatefile()` em tempo de execução, sem hardcode no código.
- O arquivo `terraform.tfvars` (que contém as senhas) está no `.gitignore`, evitando commit acidental.
- O estado do Terraform (`*.tfstate`) e os arquivos de plano (`tfplan`) também estão no `.gitignore`, porque guardam as credenciais em texto claro.
- No GitHub Actions, a senha e o CIDR do SSH vêm de secrets (`DB_PASSWORD`, `SSH_ALLOWED_CIDR`) via variáveis `TF_VAR_*`; nada fica fixo no workflow.

**4. IAM com Restrições do Learn Lab:**
- Nenhum recurso IAM é criado (aws_iam_role, aws_iam_user, aws_iam_instance_profile) para respeitar as limitações do AWS Learn Lab.
- A EC2 utiliza o instance profile `LabInstanceProfile` pré-existente (que carrega a role `LabRole`), referenciado via data source (`data "aws_iam_instance_profile" "lab_role"`).
- O LabRole já possui as permissões necessárias para a EC2 funcionar (acesso a CloudWatch logs, Systems Manager, etc.).

**5. Ausência de HTTPS:**
- A limitação do Learn Lab (sem ACM/CloudFront) impede o uso de TLS/HTTPS nativo.
- Para ambientes de produção real, seria necessário configurar certificado Let's Encrypt manualmente na EC2 ou usar um Application Load Balancer com certificado ACM.
- HTTP é aceitável apenas em ambientes educacionais/teste, nunca em produção com dados reais.

**6. Chaves SSH:**
- O Terraform espera um par de chaves SSH (arquivo `.pub`) no diretório do módulo compute para criar o `aws_key_pair`.
- A chave privada (`.pem`) nunca deve ser comitada no Git (protegida pelo `.gitignore` com padrão `*.pem`).

**7. Skip Final Snapshot:**
- `skip_final_snapshot = true` no RDS facilita testes (permite destruir o banco rapidamente), mas em produção deveria ser `false` para preservar dados em caso de exclusão acidental.

## Escalabilidade

**Limitações Atuais (AWS Learn Lab):**

A arquitetura atual é single-instance e single-AZ, adequada para ambientes educacionais com poucos usuários (< 50 simultâneos). As principais limitações são:

1. **Single EC2:** Apenas 1 instância t3.micro. Se ela falhar, o Moodle fica indisponível.
2. **RDS Single-AZ:** `multi_az = false` significa que não há réplica de standby em outra AZ. Falhas de AZ causam downtime.
3. **Sem Auto Scaling:** A carga é fixa. Picos de acesso causam lentidão ou crashes.
4. **Sem Load Balancer:** Todo o tráfego vai direto para a EC2. Não há distribuição de carga ou health checks automáticos.
5. **Créditos do Learn Lab:** O ambiente tem budget limitado (~$50), impossibilitando infraestrutura robusta.

**Como Escalar para Produção:**

Para suportar milhares de usuários simultâneos e garantir alta disponibilidade (99.9%+ SLA), seriam necessárias estas mudanças:

**1. Auto Scaling Group (ASG):**
```hcl
resource "aws_launch_template" "moodle" {
  image_id      = data.aws_ami.amazon_linux_2023.id
  instance_type = "t3.medium"
  user_data     = base64encode(templatefile(...))
  # ... configurações
}

resource "aws_autoscaling_group" "moodle" {
  min_size         = 2  # mínimo 2 instâncias para HA
  max_size         = 10 # escalar até 10 instâncias sob carga
  desired_capacity = 2
  target_group_arns = [aws_lb_target_group.moodle.arn]
  # ... configurações
}
```

**2. Application Load Balancer (ALB):**
```hcl
resource "aws_lb" "moodle" {
  load_balancer_type = "application"
  subnets            = [aws_subnet.public_a.id, aws_subnet.public_b.id]
  security_groups    = [aws_security_group.alb.id]
}

resource "aws_lb_target_group" "moodle" {
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.main.id
  
  health_check {
    path                = "/login/index.php"
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}
```

O ALB distribuiria o tráfego entre múltiplas EC2s, removeria instâncias não-saudáveis automaticamente e permitiria deploys blue/green sem downtime.

**3. RDS Multi-AZ:**
```hcl
resource "aws_db_instance" "main" {
  multi_az = true  # réplica síncrona em outra AZ
  # ... configurações
}
```

Com Multi-AZ, a AWS mantém uma réplica standby sincronizada em outra Availability Zone. Em caso de falha de hardware ou AZ, o failover automático ocorre em ~1-2 minutos.

**4. Amazon ElastiCache (Redis):**
```hcl
resource "aws_elasticache_cluster" "moodle" {
  engine          = "redis"
  node_type       = "cache.t3.micro"
  num_cache_nodes = 1
  # ... configurações
}
```

O Moodle suporta Redis como cache de sessões e queries, reduzindo drasticamente a carga no banco de dados (melhoria de 3-5x na velocidade de páginas).

**5. Amazon EFS (Storage Compartilhado):**
```hcl
resource "aws_efs_file_system" "moodle_data" {
  # ... configurações
}
```

Com múltiplas EC2s, os volumes locais não funcionam. O EFS (Elastic File System) permite que todas as instâncias compartilhem os mesmos arquivos do Moodle (uploads de alunos, plugins, temas).

**6. CloudFront + ACM (CDN + HTTPS):**
```hcl
resource "aws_cloudfront_distribution" "moodle" {
  origin {
    domain_name = aws_lb.moodle.dns_name
    origin_id   = "ALB"
  }
  
  viewer_certificate {
    acm_certificate_arn = aws_acm_certificate.moodle.arn
    ssl_support_method  = "sni-only"
  }
  # ... configurações
}
```

CloudFront cacheia assets estáticos (CSS, JS, imagens) em edge locations globalmente, reduzindo latência e carga no backend. ACM fornece certificado TLS gratuito.

**7. RDS Read Replicas:**
```hcl
resource "aws_db_instance" "read_replica" {
  replicate_source_db = aws_db_instance.main.id
  instance_class      = "db.t3.small"
  # ... configurações
}
```

Para workloads read-heavy (relatórios, dashboards), read replicas distribuem queries SELECT, aliviando a instância primária.

**8. Terraform Workspaces ou Ambientes Separados:**
```bash
terraform workspace new staging
terraform workspace new production
```

Separar ambientes (dev/staging/prod) garante que testes não afetem produção. Cada workspace teria seu próprio state file.

**Estimativa de Custos Escalado:**
- ALB: ~$20/mês
- 2x EC2 t3.medium: ~$60/mês
- RDS Multi-AZ db.t3.small: ~$60/mês
- ElastiCache Redis t3.micro: ~$15/mês
- EFS: ~$0.30/GB (assume 50GB = $15/mês)
- CloudFront: ~$10/mês (tráfego baixo)

**Total estimado produção:** ~$180/mês (vs ~$29/mês single-instance atual)

## Custo Estimado

Estimativa de custo mensal para a arquitetura implementada na região **us-east-1**, considerando uso contínuo (730 horas/mês) e instâncias On-Demand.

| Serviço | Tipo/Configuração | Custo estimado (USD/mês) |
|---|---|---|
| EC2 | t3.micro, On-Demand, 730h | $7.59 |
| RDS PostgreSQL | db.t3.micro, Single-AZ, 730h | $13.14 |
| Armazenamento RDS | 20 GB gp2 | $2.30 |
| Armazenamento EBS (EC2) | 30 GB gp3 | $2.40 |
| IPv4 público | 1 IP associado à EC2, 730h | $3.65 |
| Transferência de dados | 10 GB saída/mês (dentro dos 100 GB gratuitos) | $0.00 |
| **Total estimado** | | **$29.08** |

**Observações:**

1. **EC2 t3.micro:** $0.0104/hora × 730h = $7.59
2. **RDS db.t3.micro:** $0.018/hora × 730h = $13.14
3. **Storage RDS gp2:** $0.115/GB-mês × 20 GB = $2.30
4. **EBS gp3:** $0.08/GB-mês × 30 GB = $2.40
5. **IPv4 público:** $0.005/hora × 730h = $3.65 (cobrado pela AWS desde fev/2024)
6. **Data Transfer OUT:** os primeiros 100 GB/mês para a internet são gratuitos
7. **Data Transfer IN:** Gratuita (tráfego de entrada não é cobrado na AWS)
8. **VPC, Subnets, IGW, Route Tables, Security Groups:** Gratuitos
9. **Backups automáticos RDS:** Inclusos até 20 GB (100% do storage alocado)

**Fonte dos preços:**  
Preços On-Demand públicos de us-east-1 (EC2, RDS, EBS e IPv4), conferidos na [AWS Pricing Calculator](https://calculator.aws/).

**Créditos AWS Learn Lab:**  
O AWS Learn Lab fornece aproximadamente $50 em créditos por sessão de laboratório. A arquitetura implementada consome ~$0.97/dia ($29.08 ÷ 30 dias), permitindo cerca de 51 dias de uso contínuo com um único conjunto de créditos. Para otimizar, sempre destrua a infraestrutura com `terraform destroy` ao finalizar os testes.

**Otimização de Custos:**
- Usar `terraform destroy` após cada sessão de testes (evita cobranças de recursos parados)
- Configurar RDS com `skip_final_snapshot = true` (reduz tempo e custo de destruição)
- Considerar Reserved Instances para ambientes de longa duração (até 72% de desconto vs On-Demand)
- Em produção, usar AWS Savings Plans ou Spot Instances para EC2 (redução de 50-90%)

