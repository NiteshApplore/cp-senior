"""Grades the production branch of ./payments-service.   Usage: python3 verify.py"""
import importlib
import inspect
import os
import subprocess
import sys
import tempfile

REPO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "payments-service")
results = []


def git(*args):
    return subprocess.run(["git", "-C", REPO, *args], capture_output=True, text=True).stdout.strip()


def check(name, fn):
    try:
        ok = fn()
        msg = ""
    except Exception as e:  # noqa: BLE001
        ok, msg = False, f"  ({type(e).__name__}: {e})"
    results.append(ok)
    print(("  PASS  " if ok else "  FAIL  ") + name + ("" if ok else msg))


def raises(fn, exc=ValueError):
    try:
        fn()
    except exc:
        return True
    return False


# ---- export the production branch into a temp folder and import it from there
tmp = tempfile.mkdtemp()
subprocess.run(f'git -C "{REPO}" archive production | tar -x -C "{tmp}"', shell=True, check=True)
sys.path.insert(0, tmp)
sys.dont_write_bytecode = True
try:
    config = importlib.import_module("config")
    payments = importlib.import_module("payments")
    import_error = None
except Exception as e:  # noqa: BLE001
    import_error = e

print("\nRelease")
check("VERSION file says 2.0.1", lambda: open(os.path.join(tmp, "VERSION")).read().strip() == "2.0.1")
check("tag v2.0.1 points at the tip of production", lambda: git("rev-parse", "v2.0.1^{commit}") == git("rev-parse", "production"))
check("production test suite passes",
      lambda: subprocess.run([sys.executable, "-B", "test_payments.py"], cwd=tmp, capture_output=True).returncode == 0)

print("\nProduction still boots")
check("payments.py imports cleanly", lambda: import_error is None or (_ for _ in ()).throw(import_error))

if import_error is None:
    p = payments
    print("\nBug fixes shipped")
    check("PAY-101 convert_to_paise(19.99) == 1999", lambda: p.convert_to_paise(19.99) == 1999)
    check("PAY-102 refund larger than the charge is rejected", lambda: raises(lambda: p.refund({"amount": 100}, 150)))
    check("PAY-102 normal refund still works", lambda: p.refund({"amount": 100}, 40)["refunded"] == 40)
    check("PAY-103 amount below MIN_AMOUNT rejected", lambda: raises(lambda: p.validate_amount(0.5)))
    check("PAY-103 amount above MAX_AMOUNT rejected", lambda: raises(lambda: p.validate_amount(100001)))
    check("PAY-103 amount exactly MAX_AMOUNT allowed", lambda: p.validate_amount(100000) == 100000)
    check("PAY-104 minimum fee is 2", lambda: p.calculate_fee(10) == 2)
    check("PAY-104 normal fee unchanged (1000 -> 20)", lambda: p.calculate_fee(1000) == 20)
    check("PAY-105 negative refund rejected", lambda: raises(lambda: p.refund({"amount": 100}, -5)))
    check("PAY-106 fee rounded to 2 decimals", lambda: p.charge("ravi", 333.33)["fee"] == 6.67)

    print("\nNothing unreleased leaked into production")
    check("no refactor: still named convert_to_paise (no to_minor_units)", lambda: not hasattr(p, "to_minor_units"))
    check("no refund-reasons feature: refund(payment, amount) only",
          lambda: list(inspect.signature(p.refund).parameters) == ["payment", "amount"])
    check("no refund_history()", lambda: not hasattr(p, "refund_history"))
    check("no crypto checkout: charge(user, amount) only",
          lambda: list(inspect.signature(p.charge).parameters) == ["user", "amount"])
    check("crypto is NOT enabled in config", lambda: getattr(config, "ENABLE_CRYPTO", False) is False)
    check("no BTC in config", lambda: "BTC" not in getattr(config, "SUPPORTED_CURRENCIES", []))
    check("no dashboard.py", lambda: not os.path.exists(os.path.join(tmp, "dashboard.py")))

print("\nGit hygiene")
log = git("log", "--format=%H%x00%s%x00%b%x1e", "v2.0.0..production")
commits = [c.strip("\n").split("\x00") for c in log.split("\x1e") if c.strip()]
check("PAY-105 not applied twice (it was already hotfixed)",
      lambda: sum("PAY-105" in s for _, s, _b in commits) == 1)
dev_shas = git("log", "--format=%H %s", "v2.0.0..development").splitlines()
all_bodies = "\n".join(b for _, _s, b in commits)


def traced(subject_part):
    return any(subject_part in l and l.split()[0] in all_bodies for l in dev_shas)


def traced_106():
    merge = git("log", "--merges", "--format=%H", "-1", "development")
    branch_fix = [l.split()[0] for l in dev_shas if "round fee to 2 decimals in charge (PAY-106)" in l]
    return merge in all_bodies or any(s in all_bodies for s in branch_fix)


for ticket, part in [("PAY-101", "(PAY-101)"), ("PAY-102", "(PAY-102)"), ("PAY-103", "enforce min/max charge amount (PAY-103)"),
                     ("PAY-103 follow-up", "(follow-up to PAY-103)"), ("PAY-104", "not 20 (PAY-104)")]:
    check(f"{ticket} backport traceable to its dev commit (-x)", lambda part=part: traced(part))
check("PAY-106 backport traceable to its dev commit (-x)", traced_106)
bad = [l.split()[0] for l in dev_shas if "fix: minimum platform fee (PAY-104)" in l or l.split(" ", 1)[1].startswith("Revert")]
check("the broken PAY-104 attempt (min fee 20) and its revert were not picked",
      lambda: not any(b in body for b in bad for _, _s, body in commits))

passed = sum(results)
print(f"\n{passed}/{len(results)} checks passed")
print("Production is ready to ship v2.0.1." if passed == len(results) else "Not ready to ship yet.")
sys.exit(0 if passed == len(results) else 1)
