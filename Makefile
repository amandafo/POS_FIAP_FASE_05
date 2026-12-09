.PHONY: aws-preflight aws-plan aws-up aws-dr-up
aws-preflight:
	bash scripts/aws/preflight.sh

aws-plan:
	bash scripts/aws/infra.sh primary bootstrap
	bash scripts/aws/infra.sh primary plan

aws-up:
	bash scripts/aws/infra.sh primary apply

aws-dr-up:
	bash scripts/aws/infra.sh standby plan
	bash scripts/aws/infra.sh standby apply
