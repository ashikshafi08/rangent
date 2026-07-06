# Toward a Human-Level Mac Agent: Research Synthesis

> **Status:** Research report, not a plan. Captures the July 2026 landscape and the concrete gaps between Rangent today and "I say 'do X' and it uses the Mac like a human." A separate implementation plan should draw from the prioritized recommendations at the end.

**Question this answers:** After the visual-perception layer (ScreenCaptureKit + Gemini grounded vision, see `docs/superpowers/plans/2026-07-05-visual-perception-gemini.md`), what actually stands between Rangent and human-level operation of any Mac app — and what does the field's evidence say to build next?

**Source research (four parallel Composer 2.5 agents, web + docs):**
- [macOS control planes](77f32891-2017-429e-8004-b0a8daac9389) — every mechanism to observe/actuate the Mac
- [Computer-use agent SOTA](70ddddb8-32b8-4031-a94a-14a33339a29f) — frontier models, benchmarks, loop architecture
- [Existing Mac agents](2567085c-9ea0-4611-8735-d0a3553b56ca) — products and open source, what works/breaks
- [Human-like operation mechanics](6f8152e3-bfc9-4138-8465-20cc411317a7) — the operational glue

---

## 1. The core finding

The 2026 evidence is unusually consistent across all four research threads: **the model is no longer the bottleneck — the operational glue is.** Frontier agents now match or beat the OSWorld human baseline (~72.4%) on short desktop tasks, yet complete only **~20%** of real hour-long workflows (OSWorld 2.0, Opus 4.8: 20.6% binary completion over 500 steps). The gap between "impressive demo" and "reliably does X" is made of four things, none of which is a smarter prompt:

1. **Hybrid perception** — accessibility tree first, pixels as fallback (not pixels-only, not AX-only).
2. **Obsessive verification** — confirm every mutation actually happened before advancing.
3. **Anti-drift machinery** — loop detection, constraint memory, checkpointing on long horizons.
4. **Skill memory** — learn reusable procedures from successful runs.

Rangent's existing skeleton — generic Swift primitives, an authority kernel, an observe→act→verify→recover loop, and the "never claim success without bridge evidence" rule — is *exactly* the right shape. In fact it is stricter than most shipping products. The gaps are specific missing primitives and enforcement, detailed below.

---

## 2. Where Rangent sits in the landscape

The [existing-agents research](2567085c-9ea0-4611-8735-d0a3553b56ca) maps the field onto a spectrum and finds Rangent occupies a genuinely sparse, defensible quadrant: **resident + native Swift + generic primitives + authority kernel + hybrid perception + explicit verify/recover.**

| Competitor | What they are | Where Rangent differs |
|------------|---------------|-----------------------|
| **Peekaboo** (~4.8k★) | Mature native Swift CUA toolkit (ScreenCaptureKit + AX + CGEvent) | Rangent adds a planner loop + authority kernel + evidence rule |
| **CUA / Lume** (~19k★) | Agent in an Apple Silicon **VM** | Rangent runs on *your* real Mac with your logged-in apps |
| **UI-TARS-desktop** (~37k★) | Pure-vision, foreground, coordinate clicking | Rangent is AX-first, hybrid, and aims for background |
| **Claude Cowork / Codex CU** | Frontier models, screenshot-driven | Worse host integration; foreground takeover; TCC pain; ~50% on real tasks |
| **Simular / TuriX** | SOTA research, commercial, VM-heavy | Rangent is resident and native, not VM-isolated |
| **macos-use.dev** | AX-first MCP with the best-documented **InputGuard** (Esc + watchdog) | Rangent should borrow the InputGuard pattern wholesale |

**Win condition (from the research, verbatim in spirit):** be the agent that survives a 20-step real workflow across Mail + Electron Slack + Safari + Xcode on *your* Mac, with recoverable failures, an escape hatch, and auditable evidence — not the highest OSWorld score in a VM.

---

## 3. The macOS control-plane stack

The single most important structural insight from the [control-plane research](77f32891-2017-429e-8004-b0a8daac9389): **macOS has no unified "drive the computer" API.** There is a layered stack of partially overlapping planes, and a human-level agent must route intelligently across them rather than committing to one. Rangent currently lives almost entirely in two rows (structured UI reads + input synthesis); the rows it is missing are where a lot of the "do anything" capability hides.

| Layer | Mechanism | Best for | Rangent today |
|-------|-----------|----------|---------------|
| **Semantic** | Apple Events / AppleScript / JXA | Finder, Safari, Mail, Music, Calendar, Notes — rich dictionaries | ❌ not used |
| **Structured UI** | AXUIElement read **+ actions + settable attributes + observers** | Native AppKit, many SwiftUI, readable Electron | ⚠️ read-only tree |
| **Pixel** | ScreenCaptureKit + Vision OCR + cloud VLM | Universal fallback, verification | ✅ (screenshot + Gemini planned) |
| **Input** | CGEvent (click/type/scroll/drag), per-PID delivery | Clicks, scroll, drag, hotkeys | ⚠️ click/type/hotkey only |
| **Intent** | Shortcuts CLI / App Intents metadata | High-level Apple + opt-in third-party actions | ❌ not used |
| **Navigation** | URL schemes / `open` / Launch Services | Open apps, deep-link into states | ⚠️ app launch only |
| **Browser** | CDP (Chrome/Electron), Safari MCP | Web apps with logged-in sessions | ❌ not used |
| **Background** | AX actions, CGEventPostToPid, SkyLight SPI | Operate without stealing cursor/focus | ❌ foreground-bound |

### Highest-value missing capabilities

- **AX actuation, not just reading.** `AXUIElementPerformAction` (`AXPress`, `AXShowMenu`, `AXConfirm`) and settable attributes (`kAXValueAttribute` to set text directly, `kAXSelectedAttribute` to select rows) let the agent act **without synthesizing input events at all** — background-safe, no cursor warp, and they work on Catalyst/SwiftUI controls where synthetic CGEvent clicks silently no-op. This is the single biggest reliability upgrade available.
- **AXObserver for event-driven waiting.** Replace polling/fixed sleeps with `kAXWindowCreatedNotification`, `kAXValueChangedNotification`, `kAXFocusedUIElementChangedNotification`. This is the backbone of real `wait_until` primitives.
- **The Electron primer.** Chromium apps (Slack, Notion, Discord, VS Code, Cursor) lazily build their AX tree. Set `AXManualAccessibility = true` on the app root, settle ~500ms, then read. Without this, AX is empty and the agent is blind in exactly the apps users care about most — which is precisely where the Gemini vision fallback earns its cost.
- **Apple Events as a semantic fast-path.** For Finder/Safari/Mail/Music/Calendar, a single AppleScript command does what 10 UI clicks would, more reliably. Not the core loop, but a high-value shortcut the planner should prefer when available.
- **Local Vision OCR (`VNRecognizeTextRequest`)** as a free, on-device, private complement to cloud Gemini — ideal for reading code/terminal panels and for PII-sensitive recovery where uploading a screenshot is undesirable.

### 2026 platform hazards to encode in `doctor`

- **macOS 26 (Tahoe) silently breaks synthetic CGEvent delivery** to Safari/WebKit and Chromium renderers even with Accessibility granted. Workaround: AX actions or System Events `keystroke` (which needs `kTCCServiceAppleEvents`). The bridge should detect OS version and prefer AX/AppleScript paths for those targets.
- **Tahoe focus policy** introduced new focus-steal/flicker races; verify frontmost before and after every write.
- **Secure input** (`IsSecureEventInputEnabled()`) blocks synthetic keystrokes in password fields — but `kAXValueAttribute` writes still work.
- **TCC attribution** binds to code signature: the packaged, signed `Rangent.app` keeps permissions across rebuilds; a bare dev binary does not (this is why the earlier live smoke saw `accessibilityTrusted: false`).

---

## 4. What the frontier does, and what it teaches

From the [SOTA research](70ddddb8-32b8-4031-a94a-14a33339a29f):

**Benchmark reality (mid-2026, approximate):**

| Benchmark | Human | ~SOTA 2026 | Takeaway |
|-----------|-------|------------|----------|
| OSWorld (short tasks) | 72.4% | 72.6% (Agent S3); 85% (Claude on Verified) | Matched on short horizons |
| **OSWorld 2.0 (1+ hr workflows)** | high | **~20.6%** (Opus 4.8, 500 steps) | The real gap is long-horizon |
| ScreenSpot-Pro (grounding at 4K) | high | 87.9% (Opus 4.8) | Was 18.9% in early 2025 — grounding leapt |
| **MacArena / macOSWorld** | measured | **~31% / <5% open** | **Mac is much harder than Linux — do not trust OSWorld numbers as Mac readiness** |

**Dominant failure modes** (all four threads corroborate): GUI grounding errors on small/high-DPI targets, long-horizon state drift (dropping task constraints), verification failures (skipping the check completion depends on — agents spend <7% of budget on error repair), hidden-operation blindness (commands buried in menus), repeated failed actions without strategy change, and **hallucinated success** (declaring DONE without confirming).

**The perception debate is settled: hybrid wins.** MacArena explicitly feeds agents screenshot + AX tree together. AX gives fast, precise, structured targets; vision covers the blind spots (custom renderers, canvas, icon-only toolbars). Rangent's "AX-first, Gemini-on-recovery" is a cost-controlled version of Agent-S2's "Mixture-of-Grounding," which is SOTA.

**Coordinate grounding is the #1 production bug.** Three coordinate spaces must align: capture resolution (Retina 2×), the model's declared display space (Gemini/Claude use a 0–1000 normalized grid), and CGEvent logical points (1×). Anthropic's single biggest accuracy fix is pre-downscaling screenshots so the API doesn't silently resize them. Rangent's plan already returns `scaleFactor` and does pixel→point conversion in `vision-client.ts` — the research validates this as exactly right; the addition is a single shared `CoordinateTransform` and optional region-zoom for small targets.

**Loop architecture that beats drift:** planner/executor split, per-step reflection ("did the last action achieve the subgoal?"), trajectory-level replanning, a **constraint ledger** re-injected each turn, milestone checkpoints with rollback, aggressive summarization of completed subtasks, and loop detection (3× identical action → force replan). Behavior Best-of-N (run N trajectories, judge picks best) adds ~6pp for critical tasks.

**Learning from demonstration is now productized:** OpenAI Codex Record & Replay (June 2026) turns one macOS demo into an editable `SKILL.md`; Cua's `skills record` does the same from a VNC demo. The key insight: **playback is a guide, not a coordinate macro** — the model re-reasons against the live UI. This directly matches Rangent's earlier "teach-by-demonstration" thinking.

---

## 5. The operational glue (what makes it feel human)

From the [mechanics research](6f8152e3-bfc9-4138-8465-20cc411317a7), the practices that most improve reliability — and where Rangent stands:

**Timing & synchronization.** Observe before *and* after every mutating action. Decide "UI settled" via a cascade: event-driven (AXObserver) → semantic poll (element exists / value matches) → pixel stability (consecutive screenshot diffs < 0.1%, Playwright's "stable" = unchanged bounding box for 2 animation frames) → fixed sleep as last resort. Rangent's `mac.wait` is fixed-sleep-only today — extending it to real `wait_until` predicates is called out as the single highest-leverage primitive to add. Sane budgets: menu 2s, dialog 8s, warm launch 5s, cold launch 15–30s, page load 15–30s.

**Verification, layered strongest→weakest:** AX state assertion → structured predicate ("Save disabled", "dialog gone") → screenshot diff → OCR text present/absent → filesystem/network. Anti-hallucination: mandatory post-condition per action, an evidence bundle (`{ action, preSnapshot, postSnapshot, axDelta, verified }`) in every tool result, and confidence scoring (AX match + value change → 0.95; vision-only stable → 0.7; no observable change → 0.0, trigger recovery).

**Anti-drift:** stuck-loop detection on `(tool, normalizedTarget)` fingerprints and AX-tree hashes (3 → nudge, 5 → replan); retry budget of 3 per subgoal *with strategy change* (not identical retry); replan for recoverable UI issues, ask the human for permissions/passwords/ambiguity/irreversible actions; checkpoint completed subgoals and backtrack rather than restart.

**Focus & interruptions like a human:** activate → poll until frontmost → raise the correct window (match title, not just app) → verify frontmost before every write, abort on drift. Run an interruption scanner each observe cycle classifying popups as `blocker | dismissable | requires_human` — and **never click through security dialogs autonomously.**

**Text entry router:** native field → AX `setValue` (fast, background-safe); secure/Catalyst → AX `setValue` (bypasses the blocked CGEvent path); rich editor/terminal → clipboard paste (back up and restore the user's clipboard); short ASCII → CGEvent; IME/CJK → paste only, never per-char CGEvent. Clear existing content (Cmd+A, Delete) before setting.

**Safety mechanics** map cleanly onto the existing authority kernel: reversibility classes (`trivial` / `reversible` / `danger` / `destructive`), a destructive-action gate the agent cannot route around, dry-run/preview, trash-not-`rm`, versioned writes, and an append-only audit log. Note the research warning: users approve ~93% of permission prompts, so per-action approval is theater — **risk-tiered** gating (only irreversible actions stop) plus sandboxing is what actually works.

---

## 6. Prioritized recommendations for Rangent

Synthesized and de-duplicated across all four threads, ranked by impact-to-effort. This is the menu a future implementation plan should pull from — **not** a commitment to build all of it.

### Tier 1 — Reliability foundations (highest impact)

1. **AX actuation ladder in the bridge.** Add `AXUIElementPerformAction` (`AXPress`, `AXShowMenu`) and settable attributes (`kAXValueAttribute`, `kAXSelectedAttribute`) as first-class primitives. Escalation order: AX action → AX setValue → `CGEventPostToPid` → HID CGEvent (last resort). This alone fixes Catalyst/SwiftUI no-op clicks and unlocks background operation.
2. **Real `wait_until` primitives.** Replace fixed-sleep-only `mac.wait` with condition waits (`elementAppears`, `valueEquals`, `windowOpens`, `frontmostIs`, `spinnerGone`) backed by AXObserver with a polling fallback and hard timeout.
3. **Mandatory verify-after-act.** Every mutating primitive returns an evidence bundle with `verified: bool` (AX delta and/or screenshot ROI diff). The planner cannot advance on `verified: false` until retry budget is spent. This is the #1 missing capability per OSWorld 2.0.
4. **Single `CoordinateTransform` layer.** One place that maps model 0–1000 / capture-pixel / Retina / multi-display coordinates to CGEvent logical points. Include per-display bounds + scale in `mac.observe`. (The vision plan already does the pixel→point math; this generalizes it.)
5. **Focus lock on writes.** Verify `frontmost.bundleId == target` immediately before and after every `input.*`; abort and re-activate on drift.
6. **Electron AX primer.** Set `AXManualAccessibility = true` + 500ms settle before reading Chromium app trees; fall back to vision when the tree is still shallow.

### Tier 2 — Human competence

7. **Reflection + loop detection.** Per-step "did that work?" critic; detect 3× repeated `(tool, target)` or unchanged AX hash → force replan.
8. **Constraint/milestone memory.** Track open subgoals + hard constraints + completed checkpoints outside the chat context; re-inject a compact summary each turn to fight long-horizon drift.
9. **Text-entry router** (AX setValue / paste / CGEvent by app, length, and context; clipboard backup-restore on paste).
10. **Interruption handler** in the observe cycle (`blocker | dismissable | requires_human`), never auto-clicking security dialogs.
11. **Apple Events semantic fast-path** for Finder/Safari/Mail/Music/Calendar, chosen by the planner when it beats UI clicking.
12. **InputGuard** (borrow from macos-use.dev): CGEventTap to block user input during disruptive foreground actions, Esc to cancel, ~30s watchdog. The shared-hardware safety pattern nobody else ships well.

### Tier 3 — Production trust

13. **Risk-tiered authority kernel.** Extend the existing kernel with action classes (`read` / `reversible-write` / `irreversible`); only irreversible actions require explicit confirmation + bridge evidence.
14. **Skill recording from verified runs.** On success, distill the primitive sequence to a `SKILL.md`-style procedural memory (steps + preconditions + verification), replayed as planner context — a guide, not a macro.
15. **Local Vision OCR** primitive alongside cloud Gemini for code/terminal panels and private recovery.
16. **`doctor` macOS-compat layer.** Print major OS version and flag known-risky code paths (Tahoe CGEvent/WebKit, secure input, TCC signature attribution).
17. **Background operation** via `CGEventPostToPid` default + a visible virtual-cursor overlay (best resident-agent UX compromise); investigate SkyLight SPI for Chromium delivery.
18. **Evaluate on MacArena / macOSWorld, not OSWorld.** Linux scores overstate Mac readiness by a wide margin.

### Explicitly deprioritize

- Pixels-only loops (slow, costly, ~50% on real tasks, fails on Mac pro apps).
- Foreground takeover without an escape hatch (universally reported as unusable/scary).
- Per-app tool explosion (violates the product law in `AGENTS.md`).
- Trusting CGEvent for Safari/WebKit on macOS 26+.
- Per-action user approval as the sole safety mechanism (approval fatigue).
- VM-as-default (wrong product shape for "use *my* Mac").

---

## 7. Bottom line

Rangent's architecture is already aligned with where the field converged in 2026 — arguably ahead of shipping products on the authority-kernel and evidence discipline. "Uses the Mac like a human" is not one feature; it is the accumulation of **AX actuation (act without faking input), event-driven waits, verify-after-act enforcement, coordinate hygiene, anti-drift memory, and skill learning.** The vision layer now in flight closes the perception half. This report's Tier 1 list is the action half. Build those, measure on Mac-specific benchmarks, and the "say X, it does X" experience becomes realistic across the long tail of apps — not because the model got smarter, but because the bridge stopped letting it fool itself.
