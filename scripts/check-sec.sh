#!/bin/bash
# Standalone SEC tools. No app preferences or signing credentials are needed.
set -euo pipefail
cd "$(dirname "$0")/.."
scratch=$(mktemp -d "${TMPDIR:-/tmp}/muskometer-sec.XXXXXXXX")
trap 'rm -rf "$scratch"' EXIT
swiftc -parse-as-library -D SEC_TOOL \
    Muskometer/Services/{HoldingsFeed,HoldingsSyncServiceProtocol,Form4OwnershipParser,SECHoldingsSyncService,CompanyFactsOutstandingResolver,IssuerOutstandingSyncService}.swift \
    Muskometer/Models/TrackedPersonProfile.swift \
    Muskometer/Utilities/{MuskometerNetworking,SPCXHoldings,IssuerSharesOutstanding}.swift \
    scripts/CheckSEC.swift -o "$scratch/check"
if [[ "$#" -eq 0 ]]; then
    "$scratch/check"
elif [[ "$1" == "--generate" ]]; then
    shift
    python3 -B scripts/publish_holdings.py "$scratch/check" "$@"
else
    "$scratch/check" "$@"
fi
