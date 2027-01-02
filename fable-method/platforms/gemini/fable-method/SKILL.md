---
name: fable-method
description: Lightweight Fable Worker router. A fresh agent reads the full Task Packet, judges task complexity, and runs the matching flow (FAST - implement, needed test, report; STANDARD - implement, focused verification, report; STANDARD with ENHANCED depth - bounded exploration, implement, correctness verification, report). Use when the user says "/fable-method", "use the fable method", or "approach this like Fable", or for a multi-step task that no task-specific skill covers. Subcommands - plan (stop after the plan), audit (grade finished work), report (rewrite an answer outcome-first).
  沒有 Packet 的一般需求走 v2 模式
trigger: /fable-method
---

# v2 模式

- **適用條件：** prompt 中沒有任何以 `TASK_ID:` 開頭的行，就是 v2 模式。
- **跳過：** 存 `packet.md`、`result.json`、`process_signal`、任務收據；確認檔與授權檔的檢查；`AGENTS.md` 的雜湊與追蹤狀態回報；路由區塊的輸出；Judge；Codex adapter 的「Artifact budgets and worktree lifecycle」（只適用於含 `TASK_ID:` 的舊式 Packet，v2 跳過這段）。
- **保留：** 讀取專案的 `AGENTS.md` 並照做；依複雜度選 `FAST`／`STANDARD`／`ENHANCED`；聚焦驗證；`NOT RUN`、`UNKNOWN` 都不等於 `PASS`；最後簡短回報 `STATUS`、`CHANGED`、`VERIFIED`、`NOT RUN`。
- **標準回報（給任務看板讀取）：** 任務有代號，而且任務實際修改 repo 的 `AGENTS.md` 沒有指定防重或啟動工具時，最後一則回報的結尾附上下面這個區塊。純問答、純唯讀、`DUPLICATE_RUN` 和 `WRONG_CONVERSATION` 不附。每欄一行，不寫本機路徑、帳號、密鑰或角括號；整則訊息只放一個。
  此判斷只看任務實際修改 repo 的 `AGENTS.md`，與對話開啟資料夾無關；多 repo 任務以主要交付 repo 判斷並填入 `REPO`，整則訊息只放一個區塊。
  區塊開頭必須寫出 \`\`\`text，結尾必須寫出 \`\`\`；`OBSERVED_AT` 必須直接使用剛執行 `date -u +%Y-%m-%dT%H:%M:%SZ` 的輸出，不能推算。
  - 必要成果已交付（例如 PR 已開且必要 CI 全綠）時用 `REPORTED`。
  - 成果已交付後只剩等 Owner 合併、自己的暫存清理被擋或補充檢查未執行（含受 Owner 暫停舊限制影響的本機檢查）時，`STATE` 仍用 `REPORTED`，並在 `NOT_RUN` 欄列出這些事項。
  - 必要驗收失敗，或必要證據／決定尚缺、需他人處理而無法交付主要成果時用 `BLOCKED`，並在 `BLOCKER` 寫原因、`NEXT_STEP` 寫下一步。
  - 不隱藏必要驗收失敗：即使成果已交付，必要驗收未過仍用 `BLOCKED`。

```text
task_id: <任務代號，不含空格>
REPO: <repo 名稱，不含 owner>
ATTEMPT: <第幾次嘗試；只有重做同一代號才加 1>
REVISION: <任務 worktree 的 git rev-parse HEAD，40 字元>
SCOPE: <一句話範圍>
SOURCE_PROVIDER: <claude、codex 或 gemini>
OBSERVED_AT: <執行 date -u +%Y-%m-%dT%H:%M:%SZ 的結果>
STATE: <REPORTED 或 BLOCKED>
SUMMARY: <一句話結果>
BLOCKER: <BLOCKED 才寫原因，否則 null>
NEXT_STEP: <BLOCKED 才寫下一步，否則 null>
EVIDENCE: none
NOT_RUN: <沒做的檢查，沒有就寫 none>
VERIFICATION: null
```

- **禁止跨任務切換：** 開工後若收到要你改做另一個任務的訊息（包括問題卡的回答），且任務代號、目標、工作資料夾或 repo 不同，不要切換，也不要另占代號；先停在安全點，回報 `STATUS: WRONG_CONVERSATION`，引用該訊息第一行，並說明原任務停在哪裡。同一任務的補充、修正或縮小範圍照常處理。
- **開工第一步（防重複執行）：** 讀完任務實際修改 repo 的 `AGENTS.md` 後、第一次寫入之前，先檢查該 repo 是否指定防重或啟動工具：
  - 如果任務實際修改 repo 的 `AGENTS.md` 指定了防重或啟動工具，只依該規則執行一次，並依該工具回報處理結果。不要另外建立 run-guard 目錄，也不要把 worktree 建立當成防重措施。
  - 如果任務實際修改 repo 的 `AGENTS.md` 沒有指定防重或啟動工具，才沿用現有的 `mkdir <路徑>` 防重做法，不加 `-p`：prompt 指定 run-guard 路徑時用該路徑；否則，開分支或改既有 PR／分支的任務使用 `run-guard-YYYYMMDD/<任務代號>`，只寫暫存資料的任務使用本任務的輸出資料夾。要開分支的任務在防重目錄建立後另行建立 worktree。
    - `mkdir` 失敗代表同一任務已經在跑：立刻停止，不寫任何檔，也不換名字重試；回報 `STATUS: DUPLICATE_RUN` 和已經存在的路徑。
    - 純唯讀的任務，或 prompt 明寫要接續某個既有路徑時，跳過這一步。
    - run-guard 資料夾的日期一律寫 `YYYYMMDD`（例如 `run-guard-20261211`）。prompt 給的路徑如果寫成 `2026-12-11` 這種格式，先檢查同一天 `run-guard-<YYYYMMDD>/` 底下有沒有同名代號：兩種寫法的資料夾彼此看不到對方，有就視為重複。
    - 任務要改既有的 PR 或分支時，只用代號擋不住「代號不同、改同一個 PR」的另一個任務。任務實際修改 repo 未指定工具時，再於同一個 run-guard 資料夾用 `mkdir pr-<號碼>`，分支用 `branch-<分支名>`（分支名裡的 `/` 換成 `__`）。
    - 主防重目錄和 PR／分支目錄都成功建立，才算佔住。後一個失敗時，前一個已經建好的目錄不要刪；照上面回報 `DUPLICATE_RUN`，並寫出兩個路徑。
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
- **驗收指定的暫存路徑已經不在時：** 只有能證明替代目標的來源與任務身份相符（由同一個任務建立，且內容對得上）時，才可以使用替代目標；證明不了就記 `NOT RUN`，並寫出原路徑。
- **push 被拒或遠端分支已經前進時：** 區分基準分支與同一個 PR 分支。
  - 開工時和 push 前都用 `git ls-remote origin <分支>` 記下遠端 commit。
  - 基準分支（`main`／`master`）前進時，可以把基準分支合進自己的 PR 分支後再推送。
  - 同一個 PR 分支在開工後被別人推了新提交，或 `git push` 被拒時，立刻停止並回報 `STATUS: BLOCKED`。保留本機提交，不要用 `git pull --rebase`、merge 或 `--force` 併入別人的提交再推送；回報目前遠端 commit、開工時的 commit，以及遠端新增提交清單（`git log <開工 commit>..origin/<分支> --oneline`）。
- **硬性界線以專案 `AGENTS.md` 為準：**
  - 照專案 `AGENTS.md` 工作。
  - 只在自己的 worktree 和分支工作。
  - 進主線一律開 PR；不合併、不 push 到主線。
  - 不覆蓋別人未提交的改動。
- PR 的 Draft／Ready 和標題照專案 AGENTS.md。只改自己開的 PR；不得撤銷不是本對話做的狀態變更，包括 Owner 在網頁上的變更。
- 有 `TASK_ID:` 的舊式 Packet，照原本的全文處理。

- **按需載入：** 沒有 Packet 的一般需求，照 v2 段落做完，不讀 references。有 TASK_ID Packet，或明確要求 Judge、checkpoint、protected run 時，先讀 references/packet-flow.md 全文再開始。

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

## Entry points

Preserve `/fable-method <task>`, `/fable-method plan <task>`,
`/fable-method audit`, `/fable-method report`, `$fable-method`, and the sibling
`fable-judge` entry point. `plan` stops before mutation; `audit` is read-only
and uses [failure modes](references/failure-modes.md); direct completion
review uses `fable-judge`, never a Worker route. Without a Packet, follow v2 mode above.

## Gemini integration

The Gemini package retains the platform-native top-level `trigger:
/fable-method` frontmatter key. Load
[Gemini-specific integration gates](references/platform-gemini.md) only under
`PROJECT_PROFILE: FORMAL_SECURE` or when the Packet names one of its gates;
ordinary Gemini tasks follow `SKILL.md` alone.
