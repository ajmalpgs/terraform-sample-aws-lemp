# =============================================================
# LEMP Stack — EC2 (PHP 8.3 / Nginx) + RDS MySQL (t3.large)
# Ubuntu 24.04 LTS | Terraform
# =============================================================

# ─────────────────────────────────────────
# 1. Provider
# ─────────────────────────────────────────
provider "aws" {
  region = "us-east-1"
}

# ─────────────────────────────────────────
# 2. Data Source — Latest Ubuntu 24.04 LTS
#    (Canonical owner: 099720109477)
# ─────────────────────────────────────────
data "aws_ami" "ubuntu_24_04" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

# ─────────────────────────────────────────
# 3. Default VPC & Subnets (convenience)
#    Replace with your custom VPC if needed
# ─────────────────────────────────────────
data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# ─────────────────────────────────────────
# 4. Security Group — Web Server (EC2)
# ─────────────────────────────────────────
resource "aws_security_group" "web_sg" {
  name        = "lemp-web-sg"
  description = "Allow HTTP and SSH to the web server"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "SSH — restrict to your IP in production"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"] # ⚠️  Lock down to your IP in production
  }

  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTPS"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "lemp-web-sg" }
}

# ─────────────────────────────────────────
# 5. Security Group — RDS MySQL
#    Only accepts connections from the web SG
# ─────────────────────────────────────────
resource "aws_security_group" "db_sg" {
  name        = "lemp-db-sg"
  description = "Allow MySQL only from the web server"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description     = "MySQL from web server"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.web_sg.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "lemp-db-sg" }
}

# ─────────────────────────────────────────
# 6. DB Subnet Group (required for RDS)
# ─────────────────────────────────────────
resource "aws_db_subnet_group" "mysql_subnet_group" {
  name       = "lemp-mysql-subnet-group"
  subnet_ids = data.aws_subnets.default.ids

  tags = { Name = "lemp-mysql-subnet-group" }
}

# ─────────────────────────────────────────
# 7. RDS MySQL Instance (t3.large)
# ─────────────────────────────────────────
resource "aws_db_instance" "mysql" {
  identifier        = "lemp-mysql"
  engine            = "mysql"
  engine_version    = "8.0"          # MySQL 8.0 — latest stable on RDS
  instance_class    = "db.t3.large"
  allocated_storage = 20             # GB — increase for production
  storage_type      = "gp3"

  db_name  = "lemp_db"
  username = "lemp_admin"
  password = "ChangeMe_Str0ng!"      # ⚠️  Use aws_secretsmanager_secret in production

  db_subnet_group_name   = aws_db_subnet_group.mysql_subnet_group.name
  vpc_security_group_ids = [aws_security_group.db_sg.id]

  multi_az               = false     # Set true for high-availability production
  publicly_accessible    = false     # DB is private — accessed only via EC2
  skip_final_snapshot    = true      # Set false in production to retain backups

  backup_retention_period = 7        # Days
  deletion_protection     = false    # Set true in production

  tags = { Name = "lemp-mysql-rds" }
}

# ─────────────────────────────────────────
# 8. EC2 Web Server (Ubuntu 24.04 + Nginx + PHP 8.3)
# ─────────────────────────────────────────
resource "aws_instance" "lemp_server" {
  ami                    = data.aws_ami.ubuntu_24_04.id   # Dynamic — always latest Ubuntu 24.04
  instance_type          = "t3.large"
  vpc_security_group_ids = [aws_security_group.web_sg.id]
  key_name               = "your-key-pair-name"           # ⚠️  Replace with your actual key pair

  tags = { Name = "LEMP-PHP8.3-Ubuntu24" }

  # ── Bootstrap: Install Nginx + PHP 8.3 + configure PHP-FPM ──
  user_data = <<-EOF
    #!/bin/bash
    set -e
    export DEBIAN_FRONTEND=noninteractive

    # ── System update ──────────────────────────────────────────
    apt-get update -y
    apt-get upgrade -y
    apt-get install -y software-properties-common curl gnupg2

    # ── Ondrej PHP PPA (PHP 8.3) ───────────────────────────────
    add-apt-repository -y ppa:ondrej/php
    apt-get update -y

    # ── Nginx ──────────────────────────────────────────────────
    apt-get install -y nginx

    # ── PHP 8.3 + extensions ───────────────────────────────────
    apt-get install -y \
      php8.3-fpm \
      php8.3-mysql \
      php8.3-xml \
      php8.3-curl \
      php8.3-mbstring \
      php8.3-zip \
      php8.3-intl \
      php8.3-bcmath \
      php8.3-gd \
      php8.3-cli

    # ── MySQL client (to connect to RDS) ───────────────────────
    apt-get install -y mysql-client

    # ── Nginx — PHP-FPM site config ────────────────────────────
    cat > /etc/nginx/sites-available/default <<'NGINXCONF'
    server {
        listen 80 default_server;
        listen [::]:80 default_server;
        root /var/www/html;
        index index.php index.html index.htm;
        server_name _;

        location / {
            try_files $uri $uri/ =404;
        }

        location ~ \.php$ {
            include snippets/fastcgi-php.conf;
            fastcgi_pass unix:/run/php/php8.3-fpm.sock;
        }

        location ~ /\.ht {
            deny all;
        }
    }
    NGINXCONF

    # ── Test page ──────────────────────────────────────────────
    echo "<?php phpinfo(); ?>" > /var/www/html/index.php
    rm -f /var/www/html/index.nginx-debian.html

    # ── Start & enable services ────────────────────────────────
    systemctl enable nginx php8.3-fpm
    systemctl restart nginx php8.3-fpm
    EOF
}

# ─────────────────────────────────────────
# 9. Outputs
# ─────────────────────────────────────────
output "web_server_public_ip" {
  description = "Public IP of the LEMP web server"
  value       = aws_instance.lemp_server.public_ip
}

output "web_server_public_dns" {
  description = "Public DNS of the LEMP web server"
  value       = aws_instance.lemp_server.public_dns
}

output "rds_endpoint" {
  description = "RDS MySQL endpoint — use this as your DB_HOST"
  value       = aws_db_instance.mysql.endpoint
}

output "rds_port" {
  description = "RDS MySQL port"
  value       = aws_db_instance.mysql.port
}

output "ami_used" {
  description = "Ubuntu 24.04 AMI resolved at apply time"
  value       = data.aws_ami.ubuntu_24_04.id
}
