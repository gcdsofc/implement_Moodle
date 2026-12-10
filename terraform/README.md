# Terraform — Moodle AWS Infrastructure

Este diretório contém a infraestrutura como código (IaC) para provisionar o ambiente Moodle na AWS usando Terraform.

## 📋 Pré-requisitos

1. **Terraform instalado:** versão >= 1.5.0
2. **AWS CLI configurado:** com credenciais do AWS Learn Lab
3. **Par de chaves SSH:** para acesso à instância EC2

## 🚀 Como Usar

### 1. Configure as variáveis

Copie o arquivo de exemplo e edite com seus valores:

```bash
cp terraform.tfvars.example terraform.tfvars
```

Edite `terraform.tfvars` e preencha:
- `ssh_key_name`: nome do seu key pair na AWS
- `db_password`: senha forte para o banco de dados
- `ssh_allowed_cidr`: seu IP público (para restringir SSH)

### 2. Crie o par de chaves SSH

Gere um par de chaves e coloque a chave pública no módulo compute:

```bash
ssh-keygen -t rsa -b 4096 -f moodle-key -N ""
cp moodle-key.pub modules/compute/
```

**IMPORTANTE:** 
- A chave PRIVADA (`moodle-key`) nunca deve ser comitada no Git!
- O `.gitignore` já protege arquivos `*.pem` e `*.key`

### 3. Inicialize o Terraform

```bash
terraform init
```

Isso baixa o provider AWS e inicializa o backend.

### 4. Valide a configuração

```bash
terraform fmt      # Formata os arquivos
terraform validate # Valida a sintaxe
```

### 5. Revise o plano de execução

```bash
terraform plan
```

Revise cuidadosamente o que será criado:
- VPC e subnets
- Security Groups
- Instância EC2 t3.micro
- RDS PostgreSQL db.t3.micro

### 6. Aplique a infraestrutura

```bash
terraform apply
```

Digite `yes` quando solicitado. O processo leva ~10-15 minutos.

### 7. Acesse o Moodle

Após o `apply` concluir, o Terraform exibirá os outputs:

```
Outputs:

moodle_url = "http://ec2-XX-XX-XX-XX.compute-1.amazonaws.com"
ssh_command = "ssh -i moodle-key.pem ec2-user@ec2-XX-XX-XX-XX.compute-1.amazonaws.com"
```

Aguarde ~10-15 minutos adicionais para o user_data.sh instalar o Docker, clonar o repositório e fazer o build da imagem do Moodle. Na primeira visita, o instalador web pede os dados do banco: use o host do RDS (`terraform output rds_endpoint`, sem o `:5432`), banco `moodle`, usuário `moodle` e a senha do seu `terraform.tfvars`.

**Validar instalação:**

```bash
# Conecte via SSH
ssh -i moodle-key.pem ec2-user@<DNS_PÚBLICO_DA_EC2>

# Verifique os logs do user_data
sudo cat /var/log/user-data.log

# Verifique o status do Docker Compose
cd /home/ec2-user/moodle
docker compose ps
```

### 8. Teste o Moodle

Execute o health check:

```bash
cd ..  # volte para a raiz do projeto
./scripts/health-check.sh http://<DNS_PÚBLICO_DA_EC2>
```

Ou acesse diretamente no navegador: `http://<DNS_PÚBLICO_DA_EC2>`

### 9. Destrua a infraestrutura (quando terminar)

**IMPORTANTE:** Para evitar custos desnecessários no AWS Learn Lab, sempre destrua a infraestrutura após os testes:

```bash
terraform destroy
```

Digite `yes` quando solicitado. Isso remove TODOS os recursos criados.

## 📂 Estrutura dos Módulos

```
terraform/
├── versions.tf              # Provider AWS ~> 5.0
├── main.tf                  # Instanciação dos módulos
├── variables.tf             # Variáveis do root
├── outputs.tf               # Outputs principais
├── terraform.tfvars.example # Exemplo de variáveis
└── modules/
    ├── networking/          # VPC, subnets, IGW, security groups
    ├── compute/             # EC2 com Docker + user_data.sh
    └── database/            # RDS PostgreSQL
```

## 🔒 Segurança

- **Credenciais:** Nunca comite `terraform.tfvars`, `*.pem`, `*.key` ou `terraform.tfstate`
- **SSH:** Restrinja `ssh_allowed_cidr` ao seu IP específico (ex: "203.0.113.5/32")
- **RDS:** Está em subnet privada com `publicly_accessible = false`
- **Security Groups:** RDS aceita conexões apenas do Security Group da EC2

## ⚠️ Limitações do AWS Learn Lab

- **Sem IAM:** Não pode criar `aws_iam_role` ou `aws_iam_instance_profile` (use LabRole via data source)
- **Sem Route 53/ACM/CloudFront:** Use o DNS público da EC2 e HTTP (sem HTTPS)
- **Credenciais temporárias:** Expiram em ~4 horas. Rotacione antes de rodar `terraform apply`

## 📚 Referências

- [Terraform AWS Provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [Moodle System Requirements](https://moodledev.io/docs/gettingstarted/requirements)
- [AWS Learn Lab Setup](../docs/aws-learn-lab-setup.md)
- [Terraform Guide](../docs/terraform-guide.md)
