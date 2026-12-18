.DEFAULT_GOAL := help
.PHONY: help version bump signing-key signing-info apk

help: ## List the commands
	@grep -hE '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F ':.*## ' '{printf "  make %-14s %s\n", $$1, $$2}'

version: ## Show the app version
	@./scripts/version.sh show

bump: ## Raise the app version: 1.1.0 -> 1.1.1 (PART=minor, PART=major or VERSION=1.5.0 to choose)
	@PART="$(PART)" VERSION="$(VERSION)" ./scripts/version.sh bump

signing-key: ## Set the release signing key (creates one, or KEYSTORE=file.jks to use yours)
	@KEYSTORE="$(KEYSTORE)" KEY_ALIAS="$(KEY_ALIAS)" ./scripts/signing-key.sh set

signing-info: ## Show which key releases are signed with
	@./scripts/signing-key.sh info

apk: ## Build the release APK (needs the signing key)
	@./scripts/signing-key.sh check
	flutter build apk --release
	@./scripts/signing-key.sh verify build/app/outputs/flutter-apk/app-release.apk
