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

.PHONY: aws-platform aws-init aws-open aws-failover verify-release
aws-platform:
	bash scripts/aws/platform.sh primary
	bash scripts/aws/tag-workers.sh primary
aws-init:
	bash scripts/aws/runtime.sh primary init
aws-open:
	bash scripts/aws/open.sh primary
aws-failover:
	bash scripts/aws/failover.sh
verify-release:
	bash scripts/verify-release.sh

.PHONY: aws-down
aws-down:
	bash scripts/aws/teardown.sh

.PHONY: aws-deliver
aws-deliver:
	bash scripts/aws/deliver.sh primary

.PHONY: aws-standby-platform aws-standby-init aws-backup
aws-standby-platform:
	bash scripts/aws/platform.sh standby
aws-standby-init:
	bash scripts/aws/runtime.sh standby init
aws-backup:
	bash scripts/aws/backup.sh

.PHONY: aws-standby-ready
aws-standby-ready:
	$(MAKE) aws-dr-up
	$(MAKE) aws-standby-platform
	$(MAKE) aws-standby-init
	bash scripts/aws/deliver.sh standby
	bash scripts/aws/tag-workers.sh standby
