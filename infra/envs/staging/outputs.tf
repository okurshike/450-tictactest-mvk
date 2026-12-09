# Gleiche Output-Namen in jeder Umgebung: scripts/github-aws-config.sh liest sie für das GitHub Environment
output "frontend_url" { value = module.tictactest.frontend_url }
output "console_url" { value = module.tictactest.console_url }
output "version_url" { value = module.tictactest.version_url }
output "instance_id" { value = module.tictactest.instance_id }
output "frontend_bucket" { value = module.tictactest.frontend_bucket }
