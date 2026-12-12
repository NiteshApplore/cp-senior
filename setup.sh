#!/usr/bin/env bash
# Builds (or resets) the practice repo ./payments-service.   Usage: bash setup.sh
set -euo pipefail
cd "$(dirname "$0")"
rm -rf payments-service
mkdir payments-service && cd payments-service
git -c init.defaultBranch=production init -q

c() { git add -A && git commit -qm "$1"; }
# rep FILE OLD NEW : replace exactly one occurrence
rep() { python3 - "$@" <<'EOF'
import sys
f, old, new = sys.argv[1:4]
s = open(f).read()
assert s.count(old) == 1, f"not found once in {f}: {old!r}"
open(f, "w").write(s.replace(old, new))
EOF
}

# =====================================================================
# PRODUCTION history  ->  v2.0.0
# =====================================================================
cat > config.py <<'EOF'
CURRENCY = "INR"
MAX_AMOUNT = 100000
EOF
c "chore: add config"

cat > payments.py <<'EOF'
from config import CURRENCY, MAX_AMOUNT


def validate_amount(amount):
    if amount <= 0:
        raise ValueError("Amount must be positive")
    return amount


def charge(user, amount):
    validate_amount(amount)
    return {"user": user, "amount": amount, "currency": CURRENCY}
EOF
c "feat: charge a user"

rep payments.py 'def charge(' 'def convert_to_paise(amount):
    return int(amount * 100)


def charge('
c "feat: convert rupees to paise"

rep payments.py 'def charge(' 'def calculate_fee(amount):
    return amount * 0.02


def charge('
rep payments.py '    return {"user": user, "amount": amount, "currency": CURRENCY}' '    fee = calculate_fee(amount)
    return {"user": user, "amount": amount, "fee": fee, "currency": CURRENCY}'
c "feat: 2% platform fee"

rep payments.py 'def charge(' 'def refund(payment, amount):
    payment["refunded"] = payment.get("refunded", 0) + amount
    return payment


def charge('
c "feat: refunds"

cat > test_payments.py <<'EOF'
from payments import validate_amount, convert_to_paise, calculate_fee, refund, charge

assert validate_amount(100) == 100
assert convert_to_paise(10) == 1000
assert calculate_fee(1000) == 20
assert refund({"amount": 100}, 40)["refunded"] == 40
assert charge("asha", 500)["currency"] == "INR"
print("All production tests passed")
EOF
c "test: production test suite"

printf '# payments-service\nRun tests: python3 test_payments.py\n' > README.md
printf '__pycache__/\n' > .gitignore
c "docs: README"

echo "2.0.0" > VERSION
c "release: v2.0.0"
git tag v2.0.0

# =====================================================================
# DEVELOPMENT branch (cut from v2.0.0)
# =====================================================================
git switch -q -c development

rep payments.py 'def convert_to_paise(amount):' 'def to_minor_units(amount):'
rep test_payments.py 'convert_to_paise, ' 'to_minor_units, '
rep test_payments.py 'assert convert_to_paise(10)' 'assert to_minor_units(10)'
c "refactor: rename convert_to_paise -> to_minor_units (multi-currency prep)"

cat >> config.py <<'EOF'
MIN_AMOUNT = 1
ENABLE_CRYPTO = True
SUPPORTED_CURRENCIES = ["INR", "USD", "BTC"]
EOF
c "feat: crypto payments config (MIN_AMOUNT, ENABLE_CRYPTO, currencies)"

rep payments.py 'def refund(payment, amount):
' 'def refund(payment, amount):
    if amount <= 0:
        raise ValueError("Refund amount must be positive")
'
c "fix: reject zero/negative refunds (PAY-105)"

rep payments.py '    return int(amount * 100)' '    return int(round(amount * 100))'
c "fix: paise conversion loses 1 paisa on amounts like 19.99 (PAY-101)"

cat > dashboard.py <<'EOF'
def daily_stats(payments):
    return {"count": len(payments), "volume": sum(p["amount"] for p in payments)}
EOF
c "feat: admin dashboard stats"
DASH=$(git rev-parse HEAD)

rep payments.py 'from config import CURRENCY, MAX_AMOUNT' 'from config import CURRENCY, MAX_AMOUNT, MIN_AMOUNT'
rep payments.py '        raise ValueError("Amount must be positive")
    return amount' '        raise ValueError("Amount must be positive")
    if amount < MIN_AMOUNT or amount >= MAX_AMOUNT:
        raise ValueError("Amount out of allowed range")
    return amount'
c "fix: enforce min/max charge amount (PAY-103)"

rep payments.py '    return amount * 0.02' '    return max(amount * 0.02, 20)'
c "fix: minimum platform fee (PAY-104)"
BADFEE=$(git rev-parse HEAD)

rep payments.py 'def refund(payment, amount):
    if amount <= 0:
        raise ValueError("Refund amount must be positive")
    payment["refunded"] = payment.get("refunded", 0) + amount
    return payment' 'def refund(payment, amount, reason=""):
    if amount <= 0:
        raise ValueError("Refund amount must be positive")
    if payment.get("refunded", 0) + amount > payment["amount"]:
        raise ValueError("Refund exceeds charged amount")
    payment["refunded"] = payment.get("refunded", 0) + amount
    payment.setdefault("reasons", []).append(reason)
    return payment


def refund_history(payment):
    return payment.get("reasons", [])'
c "fix: block refunds larger than the charge (PAY-102) + refund reasons"

git revert --no-edit "$BADFEE" >/dev/null
git commit -q --amend -m "Revert \"fix: minimum platform fee (PAY-104)\"

Min fee of 20 overcharged every small payment. Reverting; correct fix to follow."

rep payments.py '    if amount < MIN_AMOUNT or amount >= MAX_AMOUNT:' '    if amount < MIN_AMOUNT or amount > MAX_AMOUNT:'
c "fix: amount equal to MAX_AMOUNT must be allowed (follow-up to PAY-103)"

# bugfix branch from the dashboard commit, merged back with a merge commit
git switch -q -c bugfix/PAY-106 "$DASH"
rep payments.py '    fee = calculate_fee(amount)' '    fee = round(calculate_fee(amount), 2)'
c "fix: round fee to 2 decimals in charge (PAY-106)"
cat > test_pay106.py <<'EOF'
from payments import charge

assert charge("ravi", 333.33)["fee"] == 6.67
print("PAY-106 test passed")
EOF
c "test: regression test for PAY-106"
git switch -q development
git merge -q --no-ff bugfix/PAY-106 -m "Merge branch 'bugfix/PAY-106' into development"
git branch -q -D bugfix/PAY-106

rep payments.py '    return amount * 0.02' '    return max(amount * 0.02, 2)'
c "fix: minimum platform fee is 2, not 20 (PAY-104)"

rep payments.py 'def charge(user, amount):' 'def charge(user, amount, currency=CURRENCY):'
rep payments.py '"currency": CURRENCY}' '"currency": currency}'
c "feat: crypto checkout - charge in any currency"

# =====================================================================
# Meanwhile: a 2am incident hotfix went straight to production
# =====================================================================
git switch -q production
rep payments.py 'def refund(payment, amount):
' 'def refund(payment, amount):
    if amount <= 0:
        raise ValueError("Refund amount must be positive")
'
c "hotfix: reject zero/negative refunds (PAY-105)"

echo
echo "Ready: $(pwd)"
echo "Now read ../TASK.md"
