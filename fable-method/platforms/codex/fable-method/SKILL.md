---
name: fable-method
description: Lightweight Fable Worker router. A fresh agent reads the full Task Packet, judges task complexity, and runs the matching flow (FAST, STANDARD, or STANDARD with ENHANCED depth), verifying only what the task needs. Use when the user invokes /fable-method, supplies a Planner Packet, or requests a non-trivial state-changing task without a more specific skill. Do not enter the implementation flow for pure questions, planning-only requests, or read-only completion reviews; route reviews to fable-judge.
  沒有 Packet 的一般需求走 v2 模式
---

# v2 模式

- **適用條件：** prompt 中沒有任何以 `TASK_ID:` 開頭的行，就是 v2 模式。
- **跳過：** 存 `packet.md`、`result.json`、`process_signal`、任務收據；確認檔與授權檔的檢查；`AGENTS.md` 的雜湊與追蹤狀態回報；路由區塊的輸出；Judge。
- **保留：** 讀取專案的 `AGENTS.md` 並照做；依複雜度選 `FAST`／`STANDARD`／`ENHANCED`；聚焦驗證；`NOT RUN`、`UNKNOWN` 都不等於 `PASS`；最後簡短回報 `STATUS`、`CHANGED`、`VERIFIED`、`NOT RUN`。
- **開工第一步（防重複執行）：** 讀完 `AGENTS.md` 後、第一次寫入之前，先用一個「已存在就失敗」的動作佔住本任務：
  - prompt 指定了 run-guard 路徑時，執行 `mkdir <該路徑>`，不加 `-p`。
  - 沒有指定時：要開分支的任務，用 `git worktree add -b <新分支> <路徑> <基準 commit>`；只寫暫存資料的任務，用 `mkdir <本任務的輸出資料夾>`，不加 `-p`。
  - 這個動作失敗，代表同一任務已經在跑：立刻停止，不寫任何檔，也不換名字重試；回報 `STATUS: DUPLICATE_RUN` 和已經存在的路徑。
  - 純唯讀的任務，或 prompt 明寫要接續某個既有路徑時，跳過這一步。
  - run-guard 資料夾的日期一律寫 `YYYYMMDD`（例如 `run-guard-20261211`）。prompt 給的路徑如果寫成 `2026-12-11` 這種格式，先檢查同一天 `run-guard-<YYYYMMDD>/` 底下有沒有同名代號：兩種寫法的資料夾彼此看不到對方，有就視為重複。
  - 任務要改既有的 PR 或分支時，只用代號擋不住「代號不同、改同一個 PR」的另一個任務。專案有 `tools/msa_run_guard.py` 就用它（`<代號> --pr <號碼>`）；沒有就在同一個 run-guard 資料夾再 `mkdir pr-<號碼>`，分支用 `branch-<分支名>`（分支名裡的 `/` 換成 `__`）。
  - 這兩個動作都成功，才算佔住。後一個失敗時，前一個已經建好的目錄不要刪（刪檔只能走專案規定的指令）；照上面回報 `DUPLICATE_RUN`，並寫出兩個路徑。
- **平台已經建好 worktree 時：** 執行環境有時已經把你放進它建立的 worktree，例如 Codex 的 worktree 模式（`~/.codex/worktrees`）。
  - 這時就在那個 worktree 裡做，不要另建一個。
  - 它的位置和 `AGENTS.md` 規定的不同，也不要因此停下。
  - 開分支改用 `git switch -c <新分支> <基準 commit>`。分支已經存在時，照上一條回報 `DUPLICATE_RUN`。
  - 回報寫出實際的 worktree 路徑。
- **接手的分支或 PR 中途被合併時：** 任務要接手既有的分支或 PR，做到一半時它可能已經被合併（`gh pr view <號碼> --json state` 是 `MERGED`）。
  - 用本機的 commit 開新分支（`git switch -c <新分支>`），push 這個新分支，再開一個 follow-up PR 進 `main`；這個 PR 一樣照下面的 Draft 規則。
  - 不要停下來問能不能開 follow-up PR；這屬於原任務的範圍。
  - 不要 push 到已合併的分支，也不要改寫已合併的 PR。
  - 回報寫出新分支、follow-up PR 號碼和已合併的原 PR 號碼。
- **驗收指定的暫存路徑已經不在時：** 驗收步驟點名的暫存路徑（系統暫存資料夾、pytest 的 basetemp 等），可能在你執行前就被清掉。
  - 執行當下在同一個上層資料夾，用同樣的命名模式列出現存的等價目標（例如點名的是 `msa-pytest.abc123`，就列出 `msa-pytest.*`），改在這些目標上執行該步驟。
  - 回報寫明原路徑已不在、用了哪個模式、找到幾個目標。
  - 不要因為原路徑不在，就把這一步回報成無法完成。照模式也找不到任何目標時，這一步記 `NOT RUN`，並寫出用過的模式。
- **push 被拒、或遠端分支已經前進時：** 任務要 push 到既有的 PR 分支時，別的任務可能同時在改它。
  - 開工時用 `git ls-remote origin <分支>` 記下遠端的 commit；push 前再查一次。
  - `git push` 被拒，或遠端的 commit 和開工時不同：立刻停止。不要用 `git pull --rebase`、merge 或 `--force` 把別人的提交併進來再 push。
  - 你的 commit 留在本機分支。回報 `STATUS: BLOCKED`，寫出遠端現在的 commit、你的起點 commit，以及遠端多出的提交清單（`git log <起點>..origin/<分支> --oneline`）。
  - prompt 明寫要你接續或併入某個其他任務的提交時，不適用。
- **硬性界線以專案 `AGENTS.md` 為準：**
  - 只在自己的 worktree 和分支工作。
  - 進 `main` 一律開 PR；不合併、不開自動合併、不 push 到 `main`。
  - 刪檔只能用 `tools/msa_delete.py` 預覽，執行由 Owner 確認。
  - 寫正式庫只能用 G1 合併指令或開獎同步指令，執行由 Owner 確認。
  - 不覆蓋別人未提交的改動。
- **驗收沒過，PR 保持 Draft：**
  - 標題保留 `[驗收未完成]`。
  - 每次用 `gh pr edit` 改標題或說明之後，都執行 `gh pr view <號碼> --json isDraft,title` 確認狀態。
  - 如果被改成 Ready，立刻執行 `gh pr ready <號碼> --undo` 改回 Draft，並在回報寫明。
  - 驗收全部通過，才拿掉標記並執行 `gh pr ready`。
- 有 `TASK_ID:` 的舊式 Packet，照原本的全文處理。

# The Fable Method

Fable is a complexity router: judge how hard the task is, run the matching
flow, and report what was observed. It guides behavior; it does not
mechanically enforce permissions.

```text
read the whole Packet → classify complexity → run that flow → report
```

## Fresh agent

Every Worker is a fresh agent. The Task Packet, plus the project rules it
names, is the complete input: read it fully, then execute. Treat the facts and
decisions it states as given.

At task entry, resolve applicable `AGENTS.md` in the Worker's own cwd and
context within the Packet's allowed scope; actually read each applicable file
before work. Report the resolved absolute path, SHA-256 of the bytes read, and
whether Git tracks it in that checkout. Compare that evidence with the Packet's
exact expected file or source ref when supplied; a Planner's copy, including a
same-named main checkout file, is not evidence of what this Worker read. If
missing or different, read the specified version if available and report the
mismatch and what was actually read. Stop only if a rule necessary for this
task's correctness or authorization cannot be obtained under the existing
hard boundaries. A nonessential missing `AGENTS.md` is not a global blocker.
This explicit read confirmation does not prove platform auto-injection.

For a read-only task with an explicit named-source boundary, scope entry
checks to the same boundary. Use exact-path Git tracking queries when only a
named rule file's tracked identity is needed. Do not perform a repository-wide
status or inventory merely as a generic workspace preflight.

By default, do not search earlier agents' transcripts or history, re-check
another agent's identity, session, or continuity, rebuild the Planner's
analysis, write checkpoints, deferred queues, ledgers, or duplicate receipts,
take protected-run slots or migrate locks, dispatch a Judge, or run a full
suite. Check a stated fact against live state only when acting on it would
otherwise fail.

## Hard boundaries

These are the only default stops.

1. No push, merge, deletion, external message, or database or cloud write
   without explicit Owner authorization in the Packet: an outward-facing,
   irreversible, destructive, production, deployment, or other high-risk
   action requires direct Owner authorization for the exact action and
   target. The Owner's words in the Packet or in this conversation count.
   An Owner authorization file that the Packet names in
   `OWNER_AUTHORIZATION_FILE` also counts, only when a line in it names
   this `TASK_ID`, the exact action and target, and a `packet_sha256`
   equal to the SHA-256 of the Packet file at the dispatch's `PACKET_FILE`
   path. Decide with the installed helper's `authorization-check`, run
   right before the action; without that command, or without `MATCH`, the
   file authorizes nothing. Never create, edit, or delete an authorization
   file.
   Without them, report `PENDING: <action> - awaiting your authorization`
   and finish the rest.
2. Never overwrite, reset, stash, clean, or discard someone else's
   uncommitted or active work.
3. `NOT RUN` is never `PASS`, and neither is `UNKNOWN`.
4. Stop only on material conflicts involving explicit authorization, write boundaries, required inputs, or overwrite protection (HARD_STOP); record noncritical observations that do not affect correctness or required acceptance as RECORD_ONLY and continue.

## First output and task class

Emit one routing block; copy the Packet's values when it supplies them. Its
position relative to loading this Skill, reading the Packet, or reading
project rules does not matter and is never an incident.
When the Packet arrives only as an attached or pasted-text file (for example
a Codex `/goal` attachment), read the complete Task Packet; if the platform
requires `get_goal`, call it. Read the Packet-named project rules and any
needed Skill references before acting.

```text
TASK_CLASS: STATE_CHANGING_IMPLEMENTATION | READ_ONLY_COMPLETION_REVIEW | PLANNING_ONLY | PURE_QA
WORKER_ROUTE: FAST | STANDARD | STANDARD_JUDGED | LOOP_JUDGED | NOT_APPLICABLE
IMPLEMENTATION_DEPTH: NORMAL | ENHANCED
JUDGE_MODE: FRESH_CONTEXT | SELF_CHECK_ONLY | NOT_APPLICABLE
```

`IMPLEMENTATION_DEPTH` applies only to `STATE_CHANGING_IMPLEMENTATION`.
`PLANNING_ONLY` and `PURE_QA` change nothing and have no route. Planning and
pure QA never dispatch a Judge. Use `READ_ONLY_COMPLETION_REVIEW` for
claimed-complete work; it is not itself a Judge trigger. Resolve its trigger
and mode before dispatch. With a mandatory trigger, use the resolved Judge
mode and no Worker route; without fresh-context capability, self-check only
and do not claim independent `VERIFIED`. When no mandatory Judge trigger
applies and mode is `NOT_APPLICABLE`, set `JUDGE_DISPATCH: SUPPRESSED`. A
mandatory Judge trigger cannot be suppressed or silently overridden.

If the work turns out simpler or harder than classified, switch flow and say
so in one line (`TASK_CLASS_RECLASSIFIED` or `ROUTE: <old> -> <new>`, with the
evidence).

## Route once

Use the Packet's route and depth when it supplies them. Otherwise judge
complexity and choose exactly one flow:

| Complexity | `WORKER_ROUTE` | `IMPLEMENTATION_DEPTH` | Flow |
|---|---|---|---|
| Simple | `FAST` | `NORMAL` | implement → the test that proves it → report |
| Normal | `STANDARD` | `NORMAL` | implement → focused verification → report |
| Hard or research | `STANDARD` | `ENHANCED` | bounded exploration → implement → correctness verification → report |

- `FAST`: one known low-risk local target, one direct acceptance check, no new
  behavior, and no Judge trigger.
- `STANDARD` with `NORMAL` depth: the default, for coupled work or one
  continuous runtime chain.
- `STANDARD` with `ENHANCED` depth: an
  [implementation-depth](references/implementation-depth.md) trigger holds,
  for example the right change is not known yet and candidates have to be
  explored, or a cheap localization leaves several root causes with different
  fixes.
- `STANDARD_JUDGED` and `LOOP_JUDGED`: the same flows plus a Judge, only when
  requested. `LOOP_JUDGED` also needs independent cards with isolated writes.
  Never fan out automatically.

After a passing FAST gate, proceed directly from named inputs → implement → required
acceptance → specifically authorized local commit/publication if applicable → handoff.
Do not process non-applicable references or repeat discovery. Once the cause
and authorized fix are known on a resolved FAST task, implement directly
without a second planning phase.

Bounded exploration is time-boxed and aimed at choosing between named
candidates; stop exploring once the choice is made. Correctness verification
names the invariants the change could break and runs the checks that would
catch a violation, preferring checks shown to fail on the unfixed code.

A mandatory Judge trigger is an explicit request: the Packet routes
`STANDARD_JUDGED` or `LOOP_JUDGED`, sets `JUDGE_MODE: FRESH_CONTEXT`, or the
Owner asks for a Judge. Fable never creates a Judge from risk categories or
file counts. A single acceptance failure is not a trigger by itself.

## Execution

- Keep writes inside the Packet's allowed scope. Adjacent files count only
  when acceptance needs them; a new outcome needs a Planner Delta.
- Match Git isolation to the data a command can write. `GIT_INDEX_FILE` selects
  a different index only; Git may still write objects to the same object
  database and update refs or other common metadata. A linked worktree has its
  own working tree, index, `HEAD`, and per-worktree metadata, but it normally
  shares the repository's common directory, object database, and ordinary
  branch refs; worktree-specific refs are separate. Removing a linked worktree
  does not itself remove shared objects or ordinary refs. An independent
  repository isolates these resources only when it has its own common directory
  and object database and uses no object alternates. Check the actual
  destination of any ref or metadata a command may write, including incidental
  writes. Require an isolation method that covers relevant shared metadata only
  when those writes are outside the Packet's authorization; do not require every
  task to create an independent repository.
- Temporary files are writes too. Put helper scripts, intermediate output,
  and diagnostic reports under `PERSISTENT_EVIDENCE_ROOT` or under a scratch
  path that the Packet, the project rules, or this skill names. Any other
  place, such as `/tmp` or a tool's default temporary directory, is out of
  scope; point tools that default there at one of those paths.
- When the repository or Packet specifies a Python interpreter, use that exact
  interpreter for every Python command, including one-line helpers and receipt
  utilities. For disk-space checks, prefer shell `df`; do not invoke system
  `python` or `python3` as a shortcut.
  Python bytecode counts too: when Python imports or runs code from a
  folder outside your write scope, run it with `-B` or with
  `PYTHONDONTWRITEBYTECODE=1` so no `__pycache__` appears there.
- For a high-disk task, record the output volume and the estimated additional
  peak capacity needed there, with units, alongside the existing before-work
  space check in the task receipt or work record. Record `unknown` when an
  estimate is unavailable. Keep the existing check's status, exit code, and
  launch behavior.
- At closure, use the existing receipt or large-file list to record the path,
  size, and reason for keeping each known large file that must remain after
  the task. Inspect only the task's permitted scope. Record `unknown` for
  unavailable details and `none` when no large files need to remain. Use the
  final reply if there is no existing receipt or large-file list.
- Keep reads inside what the Packet lets you read. Give search, status,
  diff, and listing commands explicit path operands, and check that a
  generated path list is non-empty before using it: an empty list must stop
  the command, not widen it to the whole repository. macOS `/bin/bash` is
  3.2 and has no `mapfile` or `readarray`.
- Before long historical strategy/backfill work maps strategy semantics or
  starts an expensive replay, resolve each Packet-named source pin (exact
  commit, blob, or path at revision) against only the permitted repository
  refs/object database. For Git, verify the exact commit/object and path (for
  example, `git cat-file -e <commit>^{commit}`,
  `git cat-file -e <commit>:<path>`, or
  `git cat-file -e <blob>^{blob}`) and record the resolved commit/path/blob.
  If the exact source is unavailable, leave that strategy identity unresolved
  and its source semantics `UNKNOWN`; do not map or replay that identity. A
  strategy name, ticket count, present-day adapter, or partial golden output
  cannot substitute for source semantics.
- When an exact source pin is absent locally, probe a remote only if the
  Packet explicitly allows remote source lookup and pins one exact commit or
  blob. Fetch only that object into an isolated disposable bare probe (for
  Git, `git fetch --no-tags --no-write-fetch-head <allowed-remote>
  <exact-object>`); do not fetch tags, branches, all refs, or history, and do
  not change the destination project's refs. Record exact fetch result
  separately from local presence; keep credential-bearing URLs and command
  output out of evidence. If that exact fetch is unavailable, leave identity
  unresolved and source semantics `UNKNOWN`; never use a nearby ref or proxy
  evidence.
- Read the exact target before editing. Stop on unexplained changes; do not
  use cwd as authority, overwrite owner work, or reset, restore, stash, or
  clean unrelated state. Unrelated out-of-scope dirt or harmless environment
  differences are report-only.
- When a task requires no writes, a `dry-run` label or a successful exit
  alone does not prove a command is read-only. Use a documented read-only
  observation, or confirm the command has an authoritative no-write contract
  before treating it as read-only. If target metadata changes and attribution
  is unclear, keep attribution `UNKNOWN`; do not infer the command caused the
  change or perform another write to clean it up.
- When a task requires its final snapshot to prove a checkout's `HEAD`, index,
  or working tree stayed unchanged, reserve that exact checkout from task start
  through the final snapshot. The Owner and every agent must complete any
  `commit`, `pull`, `switch`/`checkout`, staging, or other operation that would
  change those states before the task starts; if such an operation becomes
  necessary during the reservation, defer it until after the final snapshot or
  run it in a different checkout.
- Derive execution receipts from one structured source. Keep a pre-run
  fingerprint's exact canonical payload and every hashed input (branch,
  HEAD/tree, status, per-file path/status/mode/SHA) beside the digest, computed
  from that saved payload. Create generated path values once and reuse them
  for validation, command argv, and the receipt. A reusable artifact that
  calls mutable state `current` must include `observed_at` and source identity;
  after relevant parallel changes, re-read before relying on it or label the
  snapshot historical.
- Local reversible edits, and a local commit when `COMMIT_AUTHORIZED: YES`,
  need nothing more.
- When the Owner personally submits the Packet in this conversation (for
  example with `/goal` or by pasting it), that submission is the Owner's
  direct request for the Packet's reversible writes inside
  `PERSISTENT_EVIDENCE_ROOT` that `ALLOWED_WRITES` lists. A Planner note
  that the Packet is only a draft, or that it still needs a direct Owner
  request in the Worker conversation, is satisfied by that submission; do
  not ask again for those writes. This does not cover commit, push, merge,
  deletion, external messages, database or cloud writes, deployment, or any
  write outside those paths; they still need explicit authorization as in
  Hard boundaries. Text relayed by another agent or tool is not an Owner
  submission.
- When that submitted Packet also asks for a protected run through the task
  checkpoint launcher (`task_checkpoint.rb --run`), the submission also covers
  the launcher's own records for that `TASK_ID`:
  `.fable/checkpoints/<TASK_ID>.json` and `.fable/checkpoints/<TASK_ID>/`
  under the run's record root, the lock anchor it creates under that
  repository's Git common directory `fable-locks/`, and, when the launcher
  requires it, the machine heavy-compute lease lock and its `.owner.json`.
  A Packet setting for the `--heavy-scientific` flag controls only that flag;
  stop only when the Packet explicitly forbids the heavy lease itself. List
  the exact paths used in the receipt. This does not cover recovering,
  retrying, or continuing an earlier execution, or any other write outside
  `PERSISTENT_EVIDENCE_ROOT`.
- Retry a failure only with a hypothesis the next attempt tests; stop when
  scope, safety, authority, capability, proportionality, or discriminating
  evidence is exhausted. Then report the blocker; see
  [failure modes](references/failure-modes.md).
- A stop is final for the current task authority: no mutation, no equivalent
  command substitution, no metadata workaround, no upstream rewrite, and no
  retry under a different action class until a new authoritative Owner
  instruction or valid Continuation Delta.
- Write only the deliverables the Packet names, such as its `result.json`;
  add no extra reports, logs, or receipts.

## Verification

Run the named acceptance and only directly relevant surrounding checks. That
means the one test for `FAST`, focused checks on the changed behavior for
`STANDARD`, and the invariant checks for `ENHANCED`. When the declared acceptance surface
includes the directly bound consumer of a changed runtime component, run the
consumer's focused smoke alongside the focused check for that component;
checking component identity alone does not verify its consumer API.

A full suite, Judge, evidence pass, or repeated review runs only when the
Packet's acceptance names it. Once acceptance passes, stop verifying.
Verification is an observation, not a command run or "should work". Reuse
evidence from the exact same tree instead of re-running it, and label it
`REUSED_EXACT_TREE_EVIDENCE`.

If a Packet's expected count comes from a prior run and its source is readable, recount from the source before starting and report both counts.
If the recount is higher, process extra items when in scope; otherwise report `BLOCKED` with both counts and do not claim completion based on the smaller Packet count.

When the work enumerates or recomputes a set (targets, records, candidates),
take the set's expected size from the Packet or from an independent count made
before the run, and report expected and produced counts side by side. An
unexplained difference fails verification: fix it, or report `BLOCKED` with
both counts; never report `COMPLETED` over it. If no expected size can be
known, say so and state how the whole set was covered.

## Report

```text
STATUS: <what happened, in plain language>
ROUTE: <WORKER_ROUTE> / <IMPLEMENTATION_DEPTH> (<DEPTH_SOURCE>)
CHANGED: <authorized files/surfaces touched>
VERIFIED: <commands/observations and real output>
NOT RUN / BLOCKED: <checks not run and why>
RISKS: <remaining unknowns or caveats>
```

`DEPTH_SOURCE` is `PLANNER_SUPPLIED` when the Packet set the depth, else
`SKILL_FALLBACK`. Add `ENHANCED_EVIDENCE` for `ENHANCED` work and a `PENDING:`
line for anything boundary 1 held back. Never claim publication, deployment,
runtime success, or cleanup that was not observed. Add other fields only when
the Packet names them; see [reporting](references/reporting.md).

### Task receipt

When the Packet names a `PERSISTENT_EVIDENCE_ROOT` or has a `SIGNAL_POLICY`
header line, keep this receipt even if the Packet body does not mention it:

- At task start, save the Packet text exactly as received to
  `<root>/packet.md`, dropping only a leading platform command such as
  `/goal ` so the file starts with `TASK_ID:`; never replace it with a
  summary. On a same-`TASK_ID` continuation keep that file and save the new
  Packet as `packet.continuation_<N>.md`.
- `<root>/result.json` holds a `task_id` key whose value is the Packet's
  `TASK_ID` copied exactly (same case), and `task_lifecycle_state`:
  `IN_PROGRESS` at start, then `COMPLETED`, `BLOCKED`, or `ABORTED` before
  every reply, stops included. Keep any other fields the Packet asks for.
- `process_signal` follows `SIGNAL_POLICY`: write it for `ALWAYS`; for
  `ON_INCIDENT` only after an actual stop, block, abort, failed acceptance,
  or major anomaly; never without the header. It may hold only these keys:
  `trigger`; `versions` (`planner`, `planner_load_evidence`, `fable`,
  `fable_load_evidence`); `route` (`task_class`, `worker_route`, `depth`,
  `model_tier`); `cost` (`elapsed_ms`, `tokens`, `resources`, `evidence`);
  `issue` (`type`, `evidence`, `rca`, `smallest_fix`). Add no other key:
  no `status`, `summary`, `outcome`, `signal_policy`, or `attempt`.
  `trigger` is `INCIDENT` when something went wrong, else `HIGH_IMPACT`;
  `INCIDENT` also needs `issue.type`, one of `PLANNER`, `FABLE`, `PLATFORM`,
  `ENV`, `PROJECT`, `AUTH`, `UNNECESSARY_WORK`, `PERFORMANCE`, `NONE`, or
  `UNKNOWN`. Omit what was not measured. Repeat the block in the reply as
  `PROCESS_SIGNAL:`.
- Before showing tool output from a structured receipt, determine whether it
  contains per-run or payload-bearing fields. Never `cat` or dump the full
  document or rows; parse only an explicit field allowlist and report
  aggregated counts, statuses, or hashes. If a safe allowlist cannot be
  established, stop and mark the task `BLOCKED` without reproducing values.
- Before any evidence-summary identity query, finish writing a complete,
  readable `<root>/result.json`; do not claim canonical result validation
  while that file is missing.
- When a Packet requires `task_folder_bytes`, finish writing every required
  task receipt first. Then compute the task-folder total and files over 100 MB;
  update the required size fields in `result.json` and `final_reply.md`,
  recalculating until both records match the final files.
- If the installed skill has `scripts/fable_artifact_controls.py` and the
  Packet permits repository-wide checkpoint and history inventory, run
  `evidence-summary --repo <repo> --task-id <TASK_ID> --task-evidence-root <root>`
  once before replying. Omit `--repo <repo>` when the Packet names no
  repository or forbids repository reads.
- When the Packet permits task-local receipt reads but forbids repository-wide
  checkpoint enumeration or historical Task inventory, use the existing
  task-local mode with no `--repo`:
  `evidence-summary --task-id <exact Task ID> --task-evidence-root <exact Task root>`.
  A `--task-id` filter in repository mode does not prevent its earlier global
  enumeration. Record `execution_history` as
  `NOT_READ_WITHOUT_REPOSITORY`. This mode validates receipt identity,
  lifecycle, and signal fields only; it does not independently validate all
  acceptance criteria or actual execution history.
- If a continuation receipt is in a differently named root, add
  `--continuation-id <exact directory name>`. The root name and the result's
  `continuation_id` must match it, while the Packet and result still retain the
  original `task_id`; this does not change the checks' evidentiary scope.
- Fix the receipt until it reports `identity_status: MATCH`,
  `lifecycle_state_check: CANONICAL`, and a `signal.status` other than
  `INVALID`. A receipt format slip fixed this way is not an incident: it does
  not by itself make `trigger` `INCIDENT`.
- Lint, format, or test failures found and fixed during implementation, before
  final verification, are normal development and not incidents. Use
  `INCIDENT` only for a stop, block, abort, failed final acceptance, or a
  problem that remains or changed a result.

## Explicit Packet triggers

Ordinary tasks need none of these. Load a procedure only when the Packet or
the Owner explicitly asks for it, or the task actually performs the action:

| Trigger | Procedure |
|---|---|
| A Judge request (see Route once) | [Judge handoff](references/judge-handoff.md) |
| `LOOP_JUDGED` execution cards | sibling `fable-loop` |
| Push, PR, merge, or branch or worktree deletion | [Git action tiers](references/operational-gates.md#git-action-tiers) |
| A production or deployment mutation | [production mutation preflight](references/operational-gates.md#production-mutation-harness-preflight) |
| A Fable live activation | [live-activation handoff](references/operational-gates.md#exact-pinned-live-activation-compact-handoff) |
| `PROJECT_PROFILE: FORMAL_SECURE` | the strict gates in [operational gates](references/operational-gates.md) and the full evidence handoff in [reporting](references/reporting.md) |
| `WORKTREE_CLOSE_POLICY: AUTO_CLOSE_AFTER_MERGE` | [auto worktree reclaim](references/operational-gates.md#auto-worktree-reclaim) |
| CPU-heavy work on the shared workstation | [resource budget](references/operational-gates.md#shared-workstation-resource-budget) |
| A checkpoint or deferred blocked-task queue | [task checkpoints](references/task-checkpoint.md) |
| A protected or long-running launch | [protected run entrypoint](references/task-checkpoint.md#protected-run-entrypoint), [bounded launcher fallback](references/task-checkpoint.md#bounded-launcher-fallback) |
| Continuing or recovering a prior long-running execution | [long-running execution recovery](references/task-checkpoint.md#long-running-execution-recovery) |
| An ambiguous remote mutation result | [post-attempt remote observation](references/task-checkpoint.md#post-attempt-remote-observation) |

Long-running compute exclusion — the heavy compute slot, protected runs, and
device/inode locks — belongs to the B-lane launcher, not to ordinary Fable
work. Helper scripts such as `fable-method/scripts/task_checkpoint.rb` are
optional conveniences; their absence alone never blocks a task. When a
triggered procedure needs a missing helper, follow that procedure's own
fallback.

The machine-wide heavy-compute lease is paused. The launcher does not take the heavy slot or check other tasks'
heavy processes unless `FABLE_HEAVY_SCIENTIFIC_LEASE=on` is set in its environment. Do not wait for another
task's computation before starting your own; check only that no process writes to your own task's surfaces.

Other references load only when their condition applies:
[examples](references/examples.md) for a missing Packet,
[implementation depth](references/implementation-depth.md),
[authority sources](references/authority-sources.md),
[test falsifiability](references/test-falsifiability.md),
[property-based verification](references/property-based-verification.md),
[regression bisection](references/regression-bisection.md),
[diff coverage](references/diff-coverage.md),
[generic ranking](references/generic-ranking.md),
[workspace containment](references/workspace-containment.md) before a new
worktree or sibling workspace, [memory boundary](references/memory-boundary.md)
before memory writes, [flowcharts](references/flowcharts.md), and one matching
domain reference for non-coding work.

## Entry points

Preserve `/fable-method <task>`, `/fable-method plan <task>`,
`/fable-method audit`, `/fable-method report`, `$fable-method`, and the sibling
`fable-judge` entry point. `plan` stops before mutation; `audit` is read-only
and uses [failure modes](references/failure-modes.md); direct completion
review uses `fable-judge`, never a Worker route. Without a Packet, follow the
[compact flow](references/examples.md#compact-flow-without-a-packet).


## Artifact budgets and worktree lifecycle

At task start, classify the requested workspace as WORKTREE_LIFECYCLE: PERSISTENT_RESEARCH or TEMPORARY_TASK. If the Packet does not decide, use PERSISTENT_RESEARCH. A temporary task worktree may be auto-closed only when the Owner authorized that exact lifecycle before creation and the task records AUTO_CLOSE_AUTHORIZED: YES. This does not authorize cleanup of pre-existing worktrees.

Use create-worktree to prepare and create the exact absent path, branch, base ref, and task ID. For a temporary task, pass --auto-close-authorized only when the Owner approved that lifecycle before creation; the helper writes its one-use record in Git common metadata immediately before creating the worktree. Do not manually create or adopt a different path. An existing worktree has no matching preauthorization record and cannot pass the close helper.

For this local Codex installation, use scripts/fable_artifact_controls.py for disk checks, temporary Observer/debug JSONL, and eligible temporary-worktree closure. At each task start, classify its storage use and run space-check against the filesystem where the work or outputs will be written; run it again when the task ends. Less than 15 GiB free reports a warning. Less than 8 GiB adds a stronger warning when creating a research worktree or launching a high-disk task, but the work still proceeds; report the free space in the reply. Low space never blocks work. Read-only diagnostics and Owner-authorized space-recovery work report WARN_EXEMPT. The check is on demand and has no background service:

    python3 -B <installed-fable-method>/scripts/fable_artifact_controls.py space-check --path <existing-output-volume> --operation <ordinary|research-worktree|high-disk-task|read-only-diagnostic|authorized-reclaim> --phase <before|after>

Use create-worktree for every new research worktree so the space check runs immediately before git worktree add. Select persistent-research by default. Select temporary-task only when the task has that lifecycle; include --auto-close-authorized or --close-policy AUTO_CLOSE_AFTER_MERGE only when the Owner approved auto-close before the exact worktree is created:

    python3 -B <installed-fable-method>/scripts/fable_artifact_controls.py create-worktree --repo <canonical-repository> --worktree <exact-absent-path> --base <durable-base-ref> --branch <task-branch> --task-id <task-id> --lifecycle <persistent-research|temporary-task> [--auto-close-authorized] [--close-policy <PRESERVE|AUTO_CLOSE_AFTER_MERGE>] [--merge-target-ref <ref>] [--persistent-evidence-root <path>]

Launch high-disk tasks through run-gated so free space is recorded before the command starts and again after it exits; low space never blocks the command.

    python3 -B <installed-fable-method>/scripts/fable_artifact_controls.py run-gated --path <existing-output-volume> --operation <high-disk-task|ordinary|read-only-diagnostic|authorized-reclaim> -- <command and arguments>

Before launching or retrying pytest with an explicit --basetemp, validate the scratch path. It must be outside the repository and every nested Git worktree, and must not contain protected path components used by the data boundary checks. When the project's own rules name an approved scratch root inside the main checkout, pass it with --approved-root; the scratch path must then be inside that root, the root must be ignored by Git in the main checkout and outside every linked worktree, and protected path components are still rejected. If blocked, select a neutral external scratch path and validate it before launching pytest:

    python3 -B <installed-fable-method>/scripts/fable_artifact_controls.py validate-test-scratch --repo <canonical-repository> --path <pytest-basetemp> [--approved-root <approved-scratch-root>]

After a failed or blocked execution, inspect the existing records before retrying. evidence-summary reads execution JSON and its durable captures, emits source paths and SHA-256 values, identifies repeated exact output and evidence-backed problem candidates, and writes no summary file. Use candidate findings to propose the smallest change and a verification method; never automatically rewrite Skill rules from a single failure or an unverified aggregate. Treat missing retry, Judge, task-completion, and lifecycle fields as unknown rather than estimating them:

    python3 -B <installed-fable-method>/scripts/fable_artifact_controls.py evidence-summary --repo <canonical-repository> [--task-id <task-id>]

Only temporary, non-formal Observer/debug JSONL belongs in the helper's .fable/temporary/<task-id>/logs/ area. Append one JSON object per event with append-log:

    python3 -B <installed-fable-method>/scripts/fable_artifact_controls.py append-log --repo <canonical-repository> --task-id <task-id> --record-json '<one JSON object>'

It rotates at 1 MiB and caps all active and rotated log bytes at 10 MiB per task. Once the next event would exceed that budget, the helper reports its byte count and SHA-256 and drops the event. The helper does not trim formal captures, receipts, certificates, acceptance evidence, or files named by SHA256SUMS. Keep one full test-output source; summaries and other records should store its path, byte count, and SHA-256. The protected task_checkpoint.rb --run capture remains the canonical complete stdout/stderr record, and its execution JSON points to that capture.

For an authorized temporary worktree close, first save a manifest outside the worktree listing every required formal result by absolute path and SHA-256. Confirm the task is complete and all agents, project runtimes, and task-relevant recurring schedulers are finished. The helper independently checks the repository execution-claim registry, every task execution record and its durable capture, launchd and cron bindings, and open files. It checks these again after five seconds, while re-reading Git state. The worktree must have no tracked changes, untracked files, or ignored files, and its exact HEAD must be merged into the durable base ref (supporting both normal merges and verified squash merges with provenance/tree/patch evidence). Under FABLE_AUTO_WORKTREE_RECLAIM_V1, when a temporary worktree was preauthorized with AUTO_CLOSE_AFTER_MERGE, run close-temporary-worktree with the repository, worktree, base, evidence manifest, and task ID; the helper automatically verifies all safety and quiescence gates without requiring repeated manual authorization flags. Immediately before removal, the helper atomically claims the exact preauthorization record and rechecks its bytes; a missing or changed record blocks removal while preserving the worktree. It then invokes only ordinary git worktree remove with core.fsmonitor=false. It never deletes the branch or uses a force fallback. If any gate is unknown or fails, leave the worktree in place and report the specific blocker.

## Codex Runtime Materialization

- **Source-owned Script:** `fable-method/scripts/task_checkpoint.rb` is pinned to Git blob `f603a0ac237f6870df47b63519851e0c911298ca` from commit `669ea6602ee49126bfc58475e2406639e36c34a1`.
- **Materialized Runtime Asset:** the launcher is written byte-for-byte as `scripts/task_checkpoint.rb` with the manifest-declared executable mode.

- **Required Companion:** `scripts/paused_run_continuation.rb` is loaded only for `--continue-paused-run`, pinned to Git blob `91592132733be6b697bdbef667b97d9065c829c1` from commit `e6f8581cdabe21f3683b8a5d8effb6855d98a041`.
- **Execution Evidence Helper:** `scripts/execution_evidence_fingerprint.rb` is loaded only for fingerprinted `--run` requests, pinned to Git blob `d526b27ad562dc9c2ed96617ee975b6d5f8e9d85` from commit `92d609211d8276f3c804a49eb454813462fcf8d7`.
- **Local Artifact Controls:** `scripts/fable_artifact_controls.py` is a standard-library helper copied from `fable-method/scripts/fable_artifact_controls.py` with SHA-256 `d56739ab975264f868f6edbd9d69ba599e319cb45e0ec21d8bc7159e94176045`.
- **Installed Runtime:** the Codex installation path in `platforms.yaml` is deployment metadata only; this generator does not write there.
- **Live Activation:** NOT RUN. Activation is a separate operation outside this source candidate.

A Codex bundle is Runtime Distribution Ready only when every manifest-declared asset matches its declared SHA-256 and mode; pinned assets also match their Git blob. The platform generator's `--check` verifies that state. A documentation-only bundle is not Runtime Distribution Ready.
