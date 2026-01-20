# =============================================================================
# 1. نظام الحاويات (ECS Cluster)
# =============================================================================

resource "aws_ecs_cluster" "main" {
  name = "${var.project_name}-cluster"
}

# =============================================================================
# 2. الصلاحيات (IAM Roles) 
# =============================================================================

resource "aws_iam_role" "ecs_task_execution_role" {
  name = "${var.project_name}-ecs-execution-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
    }]
  })
}

# صلاحية سحب الصور واللوجز الأساسية
resource "aws_iam_role_policy_attachment" "ecs_task_execution_role_policy" {
  role       = aws_iam_role.ecs_task_execution_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# الجزء الجديد: إضافة صلاحية الـ X-Ray لتتبع أداء التطبيق (Task 5.2)
resource "aws_iam_role_policy_attachment" "ecs_xray_policy" {
  role       = aws_iam_role.ecs_task_execution_role.name
  policy_arn = "arn:aws:iam::aws:policy/AWSXRayDaemonWriteAccess"
}

# =============================================================================
# 3. وصف المهمة (Task Definition)
# =============================================================================

resource "aws_ecs_task_definition" "app" {
  family                   = "fintech-app"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.ecs_task_execution_role.arn

  container_definitions = jsonencode([{
    name      = "fintech-container"
    image     = "public.ecr.aws/docker/library/httpd:latest"
    essential = true
    portMappings = [{
      containerPort = 80
      hostPort      = 80
    }]
    # تمكين الـ Logging والـ Tracing جوه الحاوية
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = "/ecs/fintech-api"
        "awslogs-region"        = var.region
        "awslogs-stream-prefix" = "ecs"
      }
    }
  }])
}

# =============================================================================
# 4. تشغيل الخدمة (ECS Service) - بدون Load Balancer حالياً لتخطي قيود الحساب
# =============================================================================

resource "aws_ecs_service" "main" {
  name            = "${var.project_name}-service"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.app.arn
  desired_count   = 2
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = module.vpc.public_subnets 
    security_groups  = [aws_security_group.ecs_sg.id]
    assign_public_ip = true 
  }
}

# Security Group للسيرفرات (يسمح بدخول HTTP من أي مكان)
resource "aws_security_group" "ecs_sg" {
  name   = "${var.project_name}-ecs-sg"
  vpc_id = module.vpc.vpc_id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}