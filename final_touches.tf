# =============================================================================
# 1. نظام التوسعة التلقائي (ECS Auto Scaling) - Category 3.2
# =============================================================================

resource "aws_appautoscaling_target" "ecs_target" {
  max_capacity       = 4
  min_capacity       = 2
  resource_id        = "service/${aws_ecs_cluster.main.name}/${aws_ecs_service.main.name}"
  scalable_dimension = "ecs:service:DesiredCount"
  service_namespace  = "ecs"
}

resource "aws_appautoscaling_policy" "ecs_policy_cpu" {
  name               = "cpu-autoscaling"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.ecs_target.resource_id
  scalable_dimension = aws_appautoscaling_target.ecs_target.scalable_dimension
  service_namespace  = aws_appautoscaling_target.ecs_target.service_namespace

  target_tracking_scaling_policy_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageCPUUtilization"
    }
    target_value = 70.0
  }
}

# =============================================================================
# 2. نظام الكاش السريع (ElastiCache Redis) - Task 4.4
# =============================================================================

# الخطوة اللي كانت ناقصة: إنشاء مجموعة شبكات خاصة بالـ Redis
resource "aws_elasticache_subnet_group" "redis_subnets" {
  name       = "${var.project_name}-redis-subnets"
  subnet_ids = module.vpc.database_subnets # بيستخدم نفس أيبيهات الداتابيز بس في مجموعة خاصة بيه
}

resource "aws_elasticache_cluster" "redis" {
  cluster_id           = "fintech-redis"
  engine               = "redis"
  node_type            = "cache.t4g.small"
  num_cache_nodes      = 1
  parameter_group_name = "default.redis7"
  port                 = 6379
  
  # التعديل هنا: بنخليه يستخدم المجموعة اللي أنشأناها فوق
  subnet_group_name    = aws_elasticache_subnet_group.redis_subnets.name
  security_group_ids   = [aws_security_group.redis_sg.id]
}

# Security Group للـ Redis
resource "aws_security_group" "redis_sg" {
  name   = "fintech-redis-sg-new" # اسم جديد لتجنب التكرار
  vpc_id = module.vpc.vpc_id

  ingress {
    from_port   = 6379
    to_port     = 6379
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