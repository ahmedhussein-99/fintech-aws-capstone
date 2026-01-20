# =============================================================================
# 1. التشفير والأمان (KMS & Randomness)
# =============================================================================

# إنشاء مفتاح تشفير (KMS) لتشفير الداتابيز والـ S3 والـ DynamoDB
resource "aws_kms_key" "fintech_kms" {
  description             = "KMS key for FinTech Project encryption"
  deletion_window_in_days = 7
  enable_key_rotation     = true
  tags = {
    Name = "${var.project_name}-kms-key"
  }
}

# توليد كلمة سر عشوائية قوية لقاعدة البيانات
resource "random_password" "db_password" {
  length           = 16
  special          = true
  override_special = "!#$%&*()-_=+[]{}<>:?"
}

# توليد كود عشوائي لاسم الـ S3 (لأن اسم الـ S3 لازم يكون فريد عالمياً)
resource "random_string" "suffix" {
  length  = 6
  upper   = false
  special = false
}

# =============================================================================
# 2. إدارة الأسرار (Secrets Manager)
# =============================================================================

# إنشاء مخزن سري للباسورد
resource "aws_secretsmanager_secret" "db_secret" {
  name        = "${var.project_name}-db-credentials-v7"
  kms_key_id  = aws_kms_key.fintech_kms.arn
}

# تخزين بيانات الداتابيز داخل الـ Secret
resource "aws_secretsmanager_secret_version" "db_password_val" {
  secret_id     = aws_secretsmanager_secret.db_secret.id
  secret_string = jsonencode({
    username = "fintechadmin"
    password = random_password.db_password.result
    engine   = "postgres"
    port     = 5432
  })
}

# =============================================================================
# 3. قواعد البيانات العلاقية (Aurora PostgreSQL Cluster)
# =============================================================================

# Security Group للداتابيز (يسمح فقط بالاتصال من داخل الشبكة)
resource "aws_security_group" "rds_sg" {
  name        = "${var.project_name}-rds-sg"
  description = "Allow inbound traffic to Aurora from VPC"
  vpc_id      = module.vpc.vpc_id

  ingress {
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = [module.vpc.vpc_cidr_block]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# بناء Aurora Cluster بنظام التوفر العالي (Multi-AZ)
module "aurora" {
  source  = "terraform-aws-modules/rds-aurora/aws"
  version = "8.3.0"

  name           = "${var.project_name}-aurora-cluster"
  engine         = "aurora-postgresql"
  engine_version = "14.20"
  instance_class = "db.t4g.medium"

  # توزيع النسخ على منطقتين مختلفتين (Writer & Reader) لضمان الـ High Availability
  instances = {
    one = {}
    two = {}
  }

  vpc_id               = module.vpc.vpc_id
  db_subnet_group_name = module.vpc.database_subnet_group_name
  
  # السطر اللي كان فيه المشكلة (تأكد من الاسم vpc_security_group_ids)
  vpc_security_group_ids = [aws_security_group.rds_sg.id]

  master_username = "fintechadmin"
  master_password = random_password.db_password.result
  database_name   = "fintechdb"

  # التشفير باستخدام مفتاح KMS الذي أنشأناه
  storage_encrypted = true
  kms_key_id        = aws_kms_key.fintech_kms.arn
  
  apply_immediately   = true
  skip_final_snapshot = true
}

# =============================================================================
# 4. قواعد البيانات غير العلاقية (DynamoDB)
# =============================================================================

# إنشاء جدول الجلسات (Sessions Table) المطلوبة في المشروع (Task 4.2)
resource "aws_dynamodb_table" "sessions" {
  name         = "FinTechSessions"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "userId"
  range_key    = "sessionId"

  attribute {
    name = "userId"
    type = "S"
  }

  attribute {
    name = "sessionId"
    type = "S"
  }

  server_side_encryption {
    enabled     = true
    kms_key_arn = aws_kms_key.fintech_kms.arn
  }
}

# =============================================================================
# 5. تخزين الملفات (S3 Data Lake)
# =============================================================================

# إنشاء الـ S3 Bucket الخاص بالبيانات الضخمة والأرشفة (Task 4.3)
resource "aws_s3_bucket" "data_lake" {
  bucket = "fintech-data-lake-${random_string.suffix.result}"
}

# تفعيل الـ Versioning (لحماية الملفات من المسح الخطأ)
resource "aws_s3_bucket_versioning" "data_lake_v" {
  bucket = aws_s3_bucket.data_lake.id
  versioning_configuration {
    status = "Enabled"
  }
}

# تفعيل التشفير الإجباري باستخدام KMS على مستوى الـ Bucket
resource "aws_s3_bucket_server_side_encryption_configuration" "data_lake_e" {
  bucket = aws_s3_bucket.data_lake.id
  rule {
    apply_server_side_encryption_by_default {
      kms_master_key_id = aws_kms_key.fintech_kms.arn
      sse_algorithm     = "aws:kms"
    }
  }
}