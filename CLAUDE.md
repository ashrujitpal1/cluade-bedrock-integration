# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

This is a development container environment for Claude Code with AWS Bedrock integration. The repository contains DevContainer configuration files for running Claude Code in an isolated Docker environment with AWS credentials mounted from the host.

## Prerequisites

- AWS credentials must be configured on the host machine (`~/.aws/credentials` and `~/.aws/config`)
- The container mounts read-only AWS credentials from `${HOME}/.aws` on the host
- AWS profile is set to `default` and region to `us-east-1`

## Environment Configuration

The container is configured to use:
- **Claude via AWS Bedrock**: `CLAUDE_CODE_USE_BEDROCK=1`
- **Default model**: `us.anthropic.claude-sonnet-4-6`
- **AWS Region**: `us-east-1`
- **AWS Profile**: `default`

These settings are configured in `.devcontainer/devcontainer.json` under both `customizations.vscode.settings.claudeCode.environmentVariables` and `containerEnv`.

## Container Details

- Base image: Node.js 20
- Shell: zsh (default)
- Editor: nano
- User: node (non-root), with root user for specific operations
- Workspace: `/workspace`
- Config directory: `/root/.claude` (persisted via named volume)

## Initialization Scripts

- **init.sh**: Verifies AWS credentials are mounted and valid by calling `aws sts get-caller-identity`
- **init-firewall.sh**: Sets up iptables firewall rules. Currently configured to ALLOW ALL traffic for troubleshooting (lines 40-50). The commented-out sections contain stricter rules that would restrict outbound traffic to specific domains (GitHub, AWS services, Anthropic API, npm registry, etc.) using ipset.

## Important Notes

- The firewall is currently permissive (accept all) for troubleshooting purposes
- Host network is accessible from the container
- Bash history is persisted in a named volume at `/commandhistory`
- Git config from host is mounted read-only
