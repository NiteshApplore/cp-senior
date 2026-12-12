# Hints (spoilers!)

Read one at a time, only when you're stuck.

---

<details><summary>Trap 1: PAY-101 conflicts</summary>

On `development`, the function was **renamed** (`to_minor_units`) before the fix was made.
The rename is a refactor and must not ship. When the conflict appears, keep the **production
name** `convert_to_paise` and take only the fix (`int(round(amount * 100))`). Then:
`git add payments.py && git cherry-pick --continue`
</details>

<details><summary>Trap 2: PAY-102 brings extra stuff</summary>

Run `git show` on that commit: it's a fix **plus** a feature (refund `reason` + `refund_history`).
Pick it, remove the feature parts by hand, then `git commit -a --amend`.
Amending keeps the `(cherry picked from commit ...)` line that `-x` added. Also write in the
message that the feature was left out.
</details>

<details><summary>Trap 3: PAY-103 picks cleanly, but production crashes</summary>

Run the tests after every pick! The fix imports `MIN_AMOUNT`, which only exists in the
**crypto config commit**. That commit also turns crypto on. Don't pick it. Add just
`MIN_AMOUNT = 1` to `config.py` in your own small commit.
</details>

<details><summary>Trap 4: PAY-103 has two commits</summary>

A later follow-up commit fixes an off-by-one (`>=` should be `>`). Search by ticket, not just by
the first commit you see. Pick them **in order**.
</details>

<details><summary>Trap 5: there are two PAY-104 commits</summary>

The first one (minimum fee **20**) was wrong and got **reverted**. Pick only the final correct
one ("2, not 20"). Never pick a commit without checking whether it was reverted later.
</details>

<details><summary>Trap 6: PAY-105</summary>

It's already on production: someone hotfixed it at 2am. `git cherry -v production development`
marks it with `-`. Don't pick it. (If you do, Git says the pick is empty or conflicts:
`git cherry-pick --skip`.)
</details>

<details><summary>Trap 7: PAY-106 lives in a merge commit</summary>

`git cherry-pick <merge>` fails: Git asks which parent to diff against. Use
`git cherry-pick -x -m 1 <merge-hash>` (parent 1 = the development side), or pick the
branch's commits one by one.
</details>
