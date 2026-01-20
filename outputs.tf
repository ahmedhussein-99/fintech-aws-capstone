output "vpc_id" {
  description = "رقم تعريف الشبكة الأساسية"
  value       = module.vpc.vpc_id
}

output "private_subnets" {
  description = "قائمة الأيبيهات الخاصة بالسيرفرات"
  value       = module.vpc.private_subnets
}

output "database_subnet_group" {
  description = "مجموعة الشبكات الخاصة بقواعد البيانات"
  value       = module.vpc.database_subnet_group_name
}