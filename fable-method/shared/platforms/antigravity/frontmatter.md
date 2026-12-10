---
name: fable-method
description: >-
  Lightweight Fable Worker router for Antigravity. A fresh agent reads the
  full Task Packet, judges task complexity, and runs the matching flow: FAST
  (implement, needed test, report), STANDARD (implement, focused
  verification, report), or STANDARD with ENHANCED depth (bounded
  exploration, implement, correctness verification, report). A Judge,
  checkpoint, protected run, or full suite runs only when the Packet asks.
  Use when the user invokes /fable-method, says "use the fable method" or
  "approach this like Fable", when a Planner hands off approved
  implementation work, or for a non-trivial task without a more specific
  skill. Antigravity enforcement is prompt-only. Subcommands: plan, audit,
  report.
  沒有 Packet 的一般需求走 v2 模式
---
