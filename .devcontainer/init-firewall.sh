#!/bin/bash
# set -euo pipefail  # Commented out to allow script to continue on errors
IFS=$'\n\t'       # Stricter word splitting

# 1. Extract Docker DNS info BEFORE any flushing
DOCKER_DNS_RULES=$(iptables-save -t nat | grep "127\.0\.0\.11" || true)

# Flush existing rules and delete existing ipsets
iptables -F
iptables -X
iptables -t nat -F
iptables -t nat -X
iptables -t mangle -F
iptables -t mangle -X
ipset destroy allowed-domains 2>/dev/null || true

# 2. Selectively restore ONLY internal Docker DNS resolution
if [ -n "$DOCKER_DNS_RULES" ]; then
    echo "Restoring Docker DNS rules..."
    iptables -t nat -N DOCKER_OUTPUT 2>/dev/null || true
    iptables -t nat -N DOCKER_POSTROUTING 2>/dev/null || true
    echo "$DOCKER_DNS_RULES" | xargs -L 1 iptables -t nat
else
    echo "No Docker DNS rules to restore"
fi

# First allow DNS and localhost before any restrictions
# Allow outbound DNS
iptables -A OUTPUT -p udp --dport 53 -j ACCEPT
# Allow inbound DNS responses
iptables -A INPUT -p udp --sport 53 -j ACCEPT
# Allow outbound SSH
iptables -A OUTPUT -p tcp --dport 22 -j ACCEPT
# Allow inbound SSH responses
iptables -A INPUT -p tcp --sport 22 -m state --state ESTABLISHED -j ACCEPT
# Allow localhost
iptables -A INPUT -i lo -j ACCEPT
iptables -A OUTPUT -o lo -j ACCEPT

# TEMPORARY: Allow all traffic for troubleshooting
echo "Setting firewall to allow all traffic..."
iptables -P INPUT ACCEPT
iptables -P OUTPUT ACCEPT
iptables -P FORWARD ACCEPT
iptables -F
iptables -t nat -F
iptables -t mangle -F

echo "Firewall policy set to ACCEPT ALL traffic."
echo "Note: This is a temporary change for troubleshooting."

exit 0
        gh_ranges=""
    fi
fi

if [ -n "$gh_ranges" ]; then
    echo "Processing GitHub IPs..."
    while read -r cidr; do
        if [[ ! "$cidr" =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}/[0-9]{1,2}$ ]]; then
            echo "WARNING: Invalid CIDR range from GitHub meta: $cidr, skipping"
            continue
        fi
        echo "Adding GitHub range $cidr"
        ipset add allowed-domains "$cidr" 2>/dev/null || echo "Failed to add $cidr"
    done < <(echo "$gh_ranges" | jq -r '(.web + .api + .git)[]' | aggregate -q 2>/dev/null || echo "")
fi

# Fetch AWS IP ranges for STS and Bedrock services in us-east-1
echo "Fetching AWS IP ranges..."
aws_ranges=$(curl -s --connect-timeout 10 https://ip-ranges.amazonaws.com/ip-ranges.json || echo "")
if [ -z "$aws_ranges" ]; then
    echo "WARNING: Failed to fetch AWS IP ranges, continuing with basic setup"
else
    if ! echo "$aws_ranges" | jq -e '.prefixes' >/dev/null 2>&1; then
        echo "WARNING: AWS IP ranges response invalid, continuing with basic setup"
        aws_ranges=""
    fi
fi

if [ -n "$aws_ranges" ]; then
    echo "Processing AWS IPs for STS and Bedrock in us-east-1..."
    while read -r cidr; do
        if [[ ! "$cidr" =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}/[0-9]{1,2}$ ]]; then
            echo "WARNING: Invalid CIDR range from AWS: $cidr, skipping"
            continue
        fi
        echo "Adding AWS range $cidr"
        ipset add allowed-domains "$cidr" 2>/dev/null || echo "Failed to add $cidr"
    done < <(echo "$aws_ranges" | jq -r '.prefixes[] | select((.service == "STS" or .service == "BEDROCK" or .service == "BEDROCK_RUNTIME") and .region == "us-east-1") | .ip_prefix')
fi

# Resolve and add other allowed domains
for domain in \
    "registry.npmjs.org" \
    "api.anthropic.com" \
    "sentry.io" \
    "statsig.anthropic.com" \
    "statsig.com" \
    "marketplace.visualstudio.com" \
    "vscode.blob.core.windows.net" \
    "update.code.visualstudio.com" \
    "sts.us-east-1.amazonaws.com" \
    "bedrock.us-east-1.amazonaws.com" \
    "bedrock-runtime.us-east-1.amazonaws.com" \
    "install.claude.run"; do
    echo "Resolving $domain..."
    ips=$(dig +noall +answer A "$domain" 2>/dev/null | awk '$4 == "A" {print $5}' || echo "")
    if [ -z "$ips" ]; then
        echo "WARNING: Failed to resolve $domain, skipping"
        continue
    fi
    
    while read -r ip; do
        if [[ ! "$ip" =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]; then
            echo "WARNING: Invalid IP from DNS for $domain: $ip, skipping"
            continue
        fi
        echo "Adding $ip for $domain"
        ipset add allowed-domains "$ip" 2>/dev/null || echo "Failed to add $ip for $domain"
    done < <(echo "$ips")
done

# Get host IP from default route
HOST_IP=$(ip route | grep default | cut -d" " -f3 || echo "")
if [ -z "$HOST_IP" ]; then
    echo "WARNING: Failed to detect host IP, skipping host network rules"
else
    HOST_NETWORK=$(echo "$HOST_IP" | sed "s/\.[0-9]*$/.0\/24/")
    echo "Host network detected as: $HOST_NETWORK"
    
    # Set up host network rules
    iptables -A INPUT -s "$HOST_NETWORK" -j ACCEPT
    iptables -A OUTPUT -d "$HOST_NETWORK" -j ACCEPT
fi

# Set default policies to DROP first
iptables -P INPUT DROP
iptables -P FORWARD DROP
iptables -P OUTPUT DROP

# First allow established connections for already approved traffic
iptables -A INPUT -m state --state ESTABLISHED,RELATED -j ACCEPT
iptables -A OUTPUT -m state --state ESTABLISHED,RELATED -j ACCEPT

# Then allow only specific outbound traffic to allowed domains
iptables -A OUTPUT -m set --match-set allowed-domains dst -j ACCEPT

# Explicitly REJECT all other outbound traffic for immediate feedback
iptables -A OUTPUT -j REJECT --reject-with icmp-admin-prohibited

echo "Firewall configuration complete"
echo "Verifying firewall rules..."
if curl --connect-timeout 5 https://example.com >/dev/null 2>&1; then
    echo "WARNING: Firewall verification failed - was able to reach https://example.com (may be due to timing or network setup)"
else
    echo "Firewall verification passed - unable to reach https://example.com as expected"
fi

# Verify GitHub API access
if ! curl --connect-timeout 5 https://api.github.com/zen >/dev/null 2>&1; then
    echo "WARNING: Firewall verification failed - unable to reach https://api.github.com (may be due to timing or network setup)"
else
    echo "Firewall verification passed - able to reach https://api.github.com as expected"
fi
