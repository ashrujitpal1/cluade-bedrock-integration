
#!/bin/bash
set -e

echo "🚀 Setting up Claude Code + Bedrock environment..."

# Verify AWS credentials are mounted
echo "📋 Checking AWS credentials..."
if [ ! -f ~/.aws/credentials ]; then
  echo "❌ ERROR: AWS credentials not found in container!"
  echo "   Mounted from: ${localEnv:HOME}/.aws"
  echo "   Did you run 'aws configure' on your HOST machine first?"
  exit 1
fi

# Verify AWS credentials work
echo "✅ Testing AWS credentials..."
aws sts get-caller-identity --region us-east-1 || {
  echo "❌ ERROR: AWS credentials invalid!"
  exit 1
}

# Install Claude Code CLI
echo "📥 Installing Claude Code..."
curl -fsSL https://install.claude.run | bash

echo ""
echo "✅✅✅ Claude Code + Bedrock ready!"
echo ""
echo "📝 Available Claude Code commands:"
echo "   claude              - Start interactive mode"
echo "   claude /help        - See all commands"
echo "   claude /model       - Switch models (sonnet/opus/haiku)"
echo ""
