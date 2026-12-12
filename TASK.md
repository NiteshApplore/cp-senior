# 🚨 Incident: ship payments-service v2.0.1

**From:** CTO
**To:** you (senior engineer on call)

Production (`v2.0.0`) has six open bugs. Finance wants a patch release **today**.

| Ticket | Bug in production |
|---|---|
| PAY-101 | `convert_to_paise(19.99)` returns 1998 instead of 1999. We lose 1 paisa on many payments |
| PAY-102 | A refund can be bigger than the original charge |
| PAY-103 | There's no minimum or maximum charge amount. `MAX_AMOUNT` itself must still be allowed |
| PAY-104 | Tiny payments pay almost no fee. The minimum fee must be **2** |
| PAY-105 | Negative refunds are accepted |
| PAY-106 | Fees show long decimals (6.6666). Round them to 2 decimals |

The fixes have all been written by the team on `development`, but **`development` also contains
work that must NOT reach production**: a refactor, a crypto-payments feature, a dashboard and more.

## Your job

Ship **v2.0.1** on the `production` branch containing **all six fixes and nothing else**.

## Rules (the same ones a real release team follows)

1. Don't commit straight to `production`. Do the work on a branch:
   `git switch -c hotfix/v2.0.1 production`
2. Every fix you backport must be traceable to its original commit (`-x`).
3. Production must still run, and its tests must pass: `python3 test_payments.py`
4. Don't apply a fix twice.
5. When it's done: set `VERSION` to `2.0.1` and commit it, fast-forward `production`, and tag it:
   ```bash
   git switch production
   git merge --ff-only hotfix/v2.0.1
   git tag v2.0.1
   ```

## Grading

```bash
python3 verify.py        # run from this folder (cp-senior)
```
You're done when it shows **29/29**. Run it whenever you like.

To start over at any point: `bash setup.sh` (this rebuilds the repo from scratch).

## Useful commands

```bash
git log --oneline --graph --all
git show <hash>                         # what exactly does this commit change?
git cherry -v production development    # which commits are already on production?
git log development --grep=PAY-103      # find commits for a ticket
```

**There are traps.** Read every commit before you pick it. If you're stuck, `HINTS.md` has
one hint per trap. Try without it first.
