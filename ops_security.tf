# =============================================================================
# 1. المراقبة والإنذارات (CloudWatch Dashboards & Alarms) - Category 5
# =============================================================================

# لوحة تحكم مركزية لمراقبة البنك بالكامل
resource "aws_cloudwatch_dashboard" "fintech_main" {
  dashboard_name = "FinTech-Operations-Dashboard"

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 12
        height = 6
        properties = {
          metrics = [
            ["AWS/RDS", "CPUUtilization", "DBClusterIdentifier", "${module.aurora.cluster_id}"],
            ["AWS/RDS", "DatabaseConnections", "DBClusterIdentifier", "${module.aurora.cluster_id}"]
          ]
          period = 300
          stat   = "Average"
          region = var.region
          title  = "Database Health (CPU & Connections)"
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 0
        width  = 12
        height = 6
        properties = {
          metrics = [
            ["AWS/ECS", "CPUUtilization", "ServiceName", "${aws_ecs_service.main.name}", "ClusterName", "${aws_ecs_cluster.main.name}"],
            ["AWS/ECS", "MemoryUtilization", "ServiceName", "${aws_ecs_service.main.name}", "ClusterName", "${aws_ecs_cluster.main.name}"]
          ]
          period = 300
          stat   = "Average"
          region = var.region
          title  = "App Server Health (ECS Fargate)"
        }
      }
    ]
  })
}

# إنذار في حالة زيادة استهلاك الداتابيز
resource "aws_cloudwatch_metric_alarm" "db_cpu_alarm" {
  alarm_name          = "High-DB-CPU-Utilization"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = "300"
  statistic           = "Average"
  threshold           = "80" # لو زاد عن 80% يدي إنذار
  alarm_description   = "This alarm triggers if DB CPU exceeds 80%"
  
  dimensions = {
    DBClusterIdentifier = module.aurora.cluster_id
  }
}

# =============================================================================
# 2. النسخ الاحتياطي والتعافي (AWS Backup) - Category 7 (75 Points)
# =============================================================================

# إنشاء "خزنة" للنسخ الاحتياطي
resource "aws_backup_vault" "fintech_vault" {
  name        = "fintech-backup-vault"
  kms_key_arn = aws_kms_key.fintech_kms.arn
}

# خطة النسخ الاحتياطي (يومية مع الاحتفاظ بها لمدة 7 سنين حسب القانون)
resource "aws_backup_plan" "fintech_backup_plan" {
  name = "fintech-compliance-backup-plan"

  rule {
    rule_name         = "DailyBackup"
    target_vault_name = aws_backup_vault.fintech_vault.name
    schedule          = "cron(0 12 * * ? *)" # كل يوم الساعة 12 الظهر

    lifecycle {
      delete_after = 2555 # الاحتفاظ بها لمدة 7 سنين (2555 يوم) للامتثال SOC 2
    }
  }
}

# اختيار الموارد اللي هيتعمل لها Backup أوتوماتيك (الداتابيز والـ S3)
resource "aws_backup_selection" "fintech_selection" {
  iam_role_arn = aws_iam_role.backup_role.arn
  name         = "fintech-resource-selection"
  plan_id      = aws_backup_plan.fintech_backup_plan.id

  resources = [
    module.aurora.cluster_arn,
    aws_dynamodb_table.sessions.arn
  ]
}

# دور الـ IAM الخاص بالنسخ الاحتياطي
resource "aws_iam_role" "backup_role" {
  name = "fintech-backup-role"

  assume_role_policy = <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Action": "sts:AssumeRole",
      "Principal": {
        "Service": "backup.amazonaws.com"
      },
      "Effect": "Allow",
      "Sid": ""
    }
  ]
}
EOF
}

resource "aws_iam_role_policy_attachment" "backup_policy" {
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"
  role       = aws_iam_role.backup_role.name
}

# =============================================================================
# 3. مراقبة التكلفة (AWS Budgets) - Category 6 (75 Points)
# =============================================================================

resource "aws_budgets_budget" "fintech_budget" {
  name              = "fintech-monthly-cost-limit"
  budget_type       = "COST"
  limit_amount      = "100" # ميزانية 100 دولار للمشروع
  limit_unit        = "USD"
  time_unit         = "MONTHLY"

  notification {
    comparison_operator = "GREATER_THAN"
    threshold           = 80
    threshold_type      = "PERCENTAGE"
    notification_type   = "ACTUAL"
    subscriber_email_addresses = ["ahmedhusseinabd99@gmail.com"] # حط إيميلك هنا
  }
}