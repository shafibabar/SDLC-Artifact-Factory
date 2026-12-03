# Pass 12: synthesis (ranked backlog and the Architecture Review re-plan)

Date: 2026-12-03. Issue #1564. Inputs: passes 00, 01, 01b, 09, 10, 11, 13, 14, the agent pass, HANDOFF, the Wave 1 to 3 findings and decisions D045 to D049.

**Nothing outside `discovery/` is approved. Every package below needs its own "go".**

## The one-page version

**Where the plugin stands.** The inside of the repository is healthy: the automated repository check passes, the free tests passed on 2026-12-03 (pass 10), and 76 of 190 skills have been rebuilt and tested. The weak part is what happens to a person who actually uses it.

**Five things matter most.**

1. **The plugin interferes with projects that never asked for it.** Its automatic checks (called hooks) run in every folder once it is enabled. They block edits, edit `.gitignore` and install about 220 MB.
2. **The same checks can switch off without saying so.** On your Linux (WSL2) machine, rewriting a large approved document (about 50 KB or more) leaves it marked "approved".
3. **"Approved" can mean very little.** An empty product can have its Deploy phase marked approved. Small products also reach points where a helper (agent) waits for a document that will never be produced.
4. **Nobody has ever run it from start to finish.** The trial runs stopped in the second of eight phases. The skill tests mostly tell Claude which skill to use, so they do not show that a normal request would find it.
5. **The remaining skill rebuild is the largest cost.** 114 skills are left: roughly $830 to $1,650 in test runs alone, and about 155 hours of running time. It should not continue unchanged until items 1 to 4 are dealt with.

**What I recommend.**

- Fix the safety problems first (packages 1 to 4). They need no skill test runs.
- Then pay for one complete small trial run (package 5, capped at $50).
- Use what it shows to decide how much of the remaining skill work is worth paying for.
- Close the paused Architecture Review: finish its four remaining agents, drop the rest.

**What it costs to do nothing.** The plugin stays usable by you, in your own repository, if you avoid the traps. It is not safe to hand to anyone else.

## Decisions for you

| # | Question | Options | My recommendation |
|---|---|---|---|
| D1 | The licence says AGPL-3.0 in one file and MIT in another. The repository is public. Which? | (a) MIT, easy for companies to adopt; (b) AGPL-3.0, others must share changes, plus a statement about documents and code the plugin generates | **(a) MIT** if you want adoption. First confirm the AGPL file was not a deliberate choice: it arrived in your "Initial commit", the MIT line was added later during setup. Also say whether the book notes in `research/` may be redistributed. Not legal advice |
| D2 | Who is this for over the next few months? | (a) you only; (b) others too | **(a) for now.** Do D1 and the cheap cleanups; hold the rest of package 6 until package 5 passes |
| D3 | May the memory feature keep installing about 220 MB by itself? | (a) yes, but only in plugin products; (b) only when you ask | **(b)**. The simpler keyword search already works without it |
| D4 | Pay for one complete small trial run? | (a) yes, capped at $50; (b) no | **(a)**. It is the cheapest evidence about what else matters |
| D5 | What happens to skill waves 4 to 9? | A full; B lighter tests; C defect sweep then selective rebuild; D stop (see "Skill waves") | **Pause now, then C.** Confirm after package 5 |
| D6 | Architecture Review phases P5 to P9? | (a) resume as planned; (b) finish the four agents and close | **(b)** |

**One free check only you can do, before D5.** In a normal session with the plugin enabled, run `/context` (read the "Skills" row) and `/doctor`. They show whether Claude receives the skill descriptions or drops most of them.

## The backlog: seven packages, in order

Each package could be one parent issue. "Size": S is about one working session, M two to four, L more. "Cost" counts skill test runs (evals) and trial runs only; ordinary session tokens were never measured and apply to all.

| Order | Package | Size | Direct model cost | Depends on |
|---|---|---|---|---|
| 1 | Stay in its lane, never switch off silently | M | none | D3 |
| 2 | Make the records and checks tell the truth | M | none | none |
| 3 | "Approved" means something | M | none | none (after 1 is easier) |
| 4 | No dead ends at small sizes; finish four agents | M | four agent tests (cost not recorded) | 3 |
| 5 | Run it end to end | S | cap $50 | 1, 3, 4 |
| 6 | Make it handable to someone else | M | none | 1, D1, D2 |
| 7 | Skills: findability and the remaining waves | L | $0 to $1,650 | 5, `/context` check, D5 |

Packages 1 and 2 do not touch each other and could be approved together.

### Package 1: Stay in its lane, never switch off silently

**Outcome.** The plugin does nothing in a folder that holds no product. Where it does act, its checks cannot be skipped by file size, a space in a path, a missing tool or Windows line endings.

| Rank | Item | IDs | Impact |
|---|---|---|---|
| 1 | Checks act only where a product manifest exists; match `artifacts/` only at the project root (including the review agent) | P09-1 | H |
| 2 | Pass hook input on standard input, so large documents are still checked and re-approval still happens | P11-2 | H |
| 3 | No `.sdlc-memory/`, `.gitignore` change or install outside a product; install only per D3 | P09-2 | H |
| 4 | Register a document first, index afterwards; lock the registry file | P09-6 | H |
| 5 | One shared "find the project root" function for every hook, including the phase gate | P11-14, P09-18 | M |
| 6 | Quote the plugin path in every hook command | P09-20 | M |
| 7 | Name missing tools once at session start; handle Windows line endings | P11-8, P11-7 | M |
| 8 | Failed or interrupted install: record it, remove the half-made folder, keep the model cache | P11-13 | M |
| 9 | Terminology warning actually reaches Claude | P09-10 | M |
| 10 | Bundled: TDD gate accepts an empty test file; add the two new portability rules to the portability check | P09-21, P11-19 | L |

- **If skipped:** this is the likeliest reason someone uninstalls the plugin, and it already affects your own machine.
- **Note:** the `/sdlc-adr` and event-storm exemption in P09-18 belongs to package 4.
- Item 3 and item 8 shrink a lot if D3 is "only when you ask".

### Package 2: Make the records and checks tell the truth

**Outcome.** A new session starts from one short, correct "where are we", and a green check means what it appears to mean.

| Rank | Item | IDs | Impact |
|---|---|---|---|
| 1 | One correction pass on the misleading instructions and wrong counts, including the P5 record; fix or delete `/skill-refactor` | P10-3 | H |
| 2 | One home for campaign state; shrink the start-of-session reading (about 116,000 characters today) | P10-4, P00-6 | H |
| 3 | "Test what changed" sees every skill file; fail when nothing was selected; say that the "full suite" costs money | P10-5 | M |
| 4 | Gate checks that commands, hooks and agents point at things that exist | P09-14 | M |
| 5 | Fix the three real structure failures and the false one; make the layout check blocking | P10-6 | M |
| 6 | Speed up the two slow tests; run less CI for text-only changes | P10-7, P10-8 | M |
| 7 | Cut repetition in the work record (same detail, said once, same pull request). Changes your Work Record rule, so ask first | P10-9 | M |
| 8 | Tell me which project-board views you use; drop the rest of the board tooling | P10-13 | M |
| 9 | Bundled: CI checked before the board script merges; fixed agent and command counts in tests; one-off scripts and empty folders; new-machine setup file; `status` field that is `stable` everywhere; `memory-recall` has no test | P09-24, P10-14, P10-15, P11-18, P00-3, P00-2 | L |

- **If skipped:** every later session pays to read wrong or repeated text, and some regressions pass unnoticed.
- Rank 2 changes CLAUDE.md rules (session startup, README progress table). That needs your agreement.

### Package 3: "Approved" means something

**Outcome.** A phase cannot be approved out of order or with missing or altered documents, and decisions survive a move to another computer.

| Rank | Item | IDs | Impact |
|---|---|---|---|
| 1 | `complete` needs the earlier phase approved and each file present and unchanged; never move the current phase backwards | P09-3 | H |
| 2 | Decisions and open questions are read after a fresh clone; "unresolved" is not "resolved" | P09-7 | H |
| 3 | Schema and test for the phase requirements file | P09-12 | M |
| 4 | One name per artifact, each with a declaring skill | #1553 (DEF-11) | M |
| 5 | Check product config and manifest in real products; fail loudly on bad JSON | P09-11 | M |
| 6 | Compliance and multi-tenancy documents required when the config says so; name the test reports needed | P09-13 | M |
| 7 | Correct artifact type and ID in the manifest | P09-9 | M |
| 8 | Traceability: add `traces_to` to templates and count untraced entries, or drop the rule | P09-15 | M |

- **If skipped:** the main promise (gated, approved, traceable documents) cannot be relied on.
- Rank 8 touches many skill templates. It can wait for package 7 if the count is reported now.

### Package 4: No dead ends at small sizes; finish the four remaining agents

**Outcome.** A lean or standard product can pass through every phase, and all 13 agents meet the same standard. Closes #1208.

| Rank | Item | IDs | Impact |
|---|---|---|---|
| 1 | Data and Deploy say what they produce (today both lists are empty), including "no data pipeline" as a valid answer | P09-4 | H |
| 2 | Four agents stop requiring documents their size skips; bring them to the P5 standard in the same edit (data-engineer also loads no test skill) | P09-5, #1208 (DEF-12), AP-2 | H |
| 3 | One approval rule for batch versus one-by-one; same size and approval steps in `/sdlc-artifact` and `/sdlc-event-storm`; decide whether `/sdlc-adr` works before Design | P09-16, P09-23, P09-18 | M |
| 4 | Agents load most skills on demand, not all up front (backend-engineer: about 84,000 tokens before any work, estimated). Measure one run before and after | P09-8 | M |
| 5 | Bundled: 11 checklists cite a check that does not do that | P09-22 | L |

- **If skipped:** small products can stall at Design, Implement, Data or Deploy, and every agent call keeps paying for text it may not need.
- If rank 4 needs the measurement from package 5 first, move only that rank after it.

### Package 5: Run it end to end

**Outcome.** One small product goes through all eight phases in an empty repository, with a written list of what broke, what it cost and which skills were used. This package changes nothing; it produces evidence.

| Rank | Item | IDs | Impact |
|---|---|---|---|
| 1 | Complete lean run. Earlier runs stopped at Ideate (pass 01) and Strategy (01b) | S12-1 | H |
| 2 | Measure the review agent that runs after every document write; then decide: per write, or once at approval | P09-19 | M |
| 3 | Check that open questions are recorded (left unchecked in 01b) | AP-3 | L |
| 4 | Record which skills were invoked; feeds package 7 | S12-2 | M |

- **Cost.** My estimate is $15 to $50. Basis: lean Strategy cost $1.41 (01b); full-size Strategy $6.40 and one Ideate document $2.03 (01). Later phases write code and are unmeasured. Stop at $50.
- **If skipped:** later priorities rest on reading the code, not on seeing the plugin work.

### Package 6: Make it handable to someone else

**Outcome.** Another person can install it, receive updates and know what it supports. D1 and the file deletions are worth doing even if you choose "only me".

| Rank | Item | IDs | Impact | Only if others use it |
|---|---|---|---|---|
| 1 | One licence in both places; decide on `research/` | P11-1 | H | no |
| 2 | Delete `bin/`, `.lsp.json`, `.mcp.json` placeholders; add `claude plugin validate` to CI | P11-6, P11-10 | M | no |
| 3 | Marketplace file, install and removal instructions, prerequisites | P11-3 | H | yes |
| 4 | Version: remove it or bump it on each release | P11-4 | H | yes |
| 5 | Say what stacks are supported; warn at `/sdlc-start`; add JavaScript to the TDD gate | P11-5 | M | yes (gate part: no) |
| 6 | Installed skills stop pointing at `CLAUDE.md` (24 files in 18 skills), which users never receive | P11-12 | M | yes |
| 7 | Command permissions so users are not prompted repeatedly | P09-17 | M | yes |
| 8 | State "macOS, Linux and WSL2 only" | P11-9 | M | yes |
| 9 | Bundled: your name in agent headers and examples; checks that could not run must not report a pass | P11-17, P11-16 | L | yes |

- **If skipped:** nobody can install it normally, and the licence conflict stays in a public repository.

### Package 7: Skills: findability and the remaining waves

**Outcome.** Money spent on skills goes where it changes what a user gets.

| Rank | Item | IDs | Impact |
|---|---|---|---|
| 1 | Run `/context` and `/doctor`. If descriptions are dropped, shorten them (key use first) and add a limit to the check | P10-2, P11-15 | M (see challenges) |
| 2 | Add a few test cases that do **not** name the skill, to see whether it is found | S12-2 | M |
| 3 | Choose the wave option and correct the quoted cost ($4.50 to $7 is one run, not one skill) | P10-1 | H |
| 4 | Close promises already made: pipeline jobs and make targets that D048 decisions rely on, and the matching platform-engineer duties (D049.3) | DEF-3 | H |
| 5 | Other deferred skill work, done with its wave | DEF-1, DEF-2, DEF-4, DEF-5 | M |
| 6 | Decide the fate of skills no agent or command mentions | AP-1 | L |
| 7 | Record which skill version last passed its tests | P10-10 | M |

## Skill waves 4 to 9

114 skills remain. Cost per skill, from 181 test result files on this machine (58 skills, $606): median $7.25, mean $10.45. Wave 2 recorded $14.50; Wave 3 about $10.80 ($260 for 24).

| Wave | Area | Skills | Test-run cost, full treatment |
|---|---|---|---|
| 4 | platform and observability | 26 | $190 to $375 |
| 5 | security | 9 | $65 to $130 |
| 6 | data and governance | 22 | $160 to $320 |
| 7 | frontend and UX | 17 | $125 to $245 |
| 8 | backend Go (with the workflow-engine skill) | 20 | $145 to $290 |
| 9 | backend Python | 20 | $145 to $290 |
| | **Total** | **114** | **$830 to $1,650** |

The ranges are skill count times $7.25 and times $14.50. They exclude the tokens of the writer, the test author and the main session.

| Option | What you get | Test-run cost | What you give up |
|---|---|---|---|
| A. Continue as planned | All 114 rebuilt and tested | $830 to $1,650, about 155 hours | Money and weeks of usage limits |
| B. Rebuild all, light test (one case, one run, no comparison) | All rebuilt | roughly $25 to $50 (my arithmetic from the median run, not measured); writing tokens unchanged | Proof that each skill beats plain Claude |
| **C. Sweep, then select (recommended)** | Read all 114 for broken, dangerous or contradictory content and fix only that; then full treatment for the roughly 25 that the trial run shows matter | no test runs for the sweep (precedent: #1477); about $180 to $360 for 25 | Depth on rarely used skills |
| D. Stop | Nothing further | $0 | Unfound defects stay. Earlier waves did find real ones (code that could not run, instructions that could hit real environments) |

- **Order under C:** platform first (it holds the promised pipeline work), then security.
- **Park until a product needs them:** Python twins and stack variants (RabbitMQ, MongoDB, gRPC). Merging variants is a later question.
- **If `/context` shows descriptions are dropped:** do not spend more on description wording until they fit. Fewer or shorter descriptions then become a case for merging variants.
- Options B and C relax the rule that every rebuilt skill gets a test suite that beats the baseline.

## Architecture Review phases P5 to P9

Checked with `gh` (read-only): parents #780, #805, #1183 and #1191 (P1 to P4) are closed; #777 is closed; **#1208 (P5) is open**; I found no issues for P6 to P9. The catalog shows 9 agents with the P5 fields, so 4 remain. `sdlc-context.json` records 6 of 15 children and other places 5 of 15.

| Phase | Recommendation | Reason | Where the useful part goes |
|---|---|---|---|
| P5 agent refactor | **Change**: finish the 4 agents as ordinary work, close #1208 | They carry a real defect (P09-5). No integration branch or campaign ceremony is needed | Package 4 |
| P6 hook refactor | **Drop** | Pass 09 has already done the audit and found concrete bugs. Fix those, not "one child per hook" | Packages 1 and 3 |
| P7 commands and workflow-as-data | **Drop** | The phase requirements file and `product-state.py` (proposals 13 and 14) already hold the workflow as data. `workflow.schema.json` has no instances. No finding asks for more | Command fixes in packages 4 and 6; delete the unused schema in package 2 |
| P8 test infrastructure | **Drop as a phase** | The skill test runner replaced much of it. What remains are named small fixes | Packages 2 and 3 |
| P9 catalog-driven generation | **Drop** | Nothing at run time reads the catalog today (P10-12) and no finding asks for generated documents | Nowhere |

Closing the campaign also means removing it from the session-startup reading (package 2). Revisit P7 only if the trial run shows commands failing for lack of structure.

## What I challenge

| Finding | Challenge | What I checked |
|---|---|---|
| P10-2 (rated H) | Treat as **M until observed**. The documentation does say the listing gets 1% of the context window and drops overflow. But agents preload skills or load them by name, and commands call agents by name, so the main loss would be on free-form requests | Re-read the skills documentation page today. Not observed in a session |
| P11-15 (46,837 tokens added to every session) | Probably overstated: it cannot hold together with a 1% budget unless the estimate ignores the cut. Do not quote it as a cost | Not verified |
| P10-1 ($1,200 to $1,650) | The low end leans on a mean that a few expensive skills pull up. The median gives about $830. The total with writing tokens is higher than either | Recomputed from the result files |
| P10-3 (H) | High for the maintainer, no effect on a user. Kept early because it is cheap | Note: `CLAUDE.md` on disk has a current "Resume here" line dated 2026-12-03; the checklist instruction at line 16 and the stale counts remain |
| P11-3, P11-4 (H) | High only if others will use it (D2) | Documentation only for P11-4 |
| P11-9 | Low confidence. The claim that native Windows might block every edit is unproven | Not tested |
| P09-4, P09-6, P09-19 | The defect is real or plausible, the effect is unknown: model behaviour, how often, and cost were not measured | Package 5 measures them |
| P10-11 (share duplicated scripts) | **Rejected for now.** Copy tests guard some of the drift, and sharing breaks self-contained skill folders. Revisit if one bug has to be fixed twice | Read |
| P10-12 (stop committing the catalog) | **Rejected for now.** No harm observed with one person working sequentially, and changing it means rewriting a blocking check | Read |
| P11-11 (ship only the plugin, move it to a subfolder) | **Rejected for now.** Moving every path is costly for a saving of about 9 MB. The rights question about `research/` is real and is handled under D1 | Read |

**New in this synthesis.**

- **S12-1:** no run has gone past Ideate, so Design to Customer Validation have never been seen working as installed. Source: passes 01 and 01b.
- **S12-2:** the skill tests mostly force the skill. Of 232 test prompts, 216 name the skill under test and 202 say "use" or "using" followed by "skill". A pass therefore shows the content helps once loaded, not that Claude finds it. Counted by script.

## What was reproduced and what was only read

| Level | Findings |
|---|---|
| Reproduced independently by the main session | P09-1, P09-2, P09-3, P11-2 |
| Confirmed by the main session | The P11-1 licence conflict; 190 skills and 76 test suites |
| Re-checked in this pass by reading or counting | P09-4, P09-5, P09-15 (31 of 130 templates by my count, pass 09 had 133), P09-20, P10-1 cost totals, P10-5, P10-14, P11-6 and P11-10 (files present), P11-12 (24 files), P11-17 (13 agents) |
| Reproduced by the original pass only | The remaining findings that pass 09 or 11 marks "Reproduced" |
| Read only | Everything else |

## Considered and left out

| Item | Why |
|---|---|
| P00-1, P00-4 | Fixed (CI runs script tests; product state replaced the shared context file, #1284) |
| P00-5 | Overtaken: commands now carry product-state and approval steps; the rest goes with P7 |
| Dogfood defects #1247 to #1258 | All closed |
| Methodology review failing for agent-written files (01b) | Reported fixed by adding `Skill` to agent tools (#1290). Package 5 confirms it |
| W1, W2, W3 findings and live bugs L1 to L10 | Input to waves 1 to 3, which are merged. I did not re-verify them one by one |
| DEF-6 TypeScript 7, DEF-7 mutmut 3.9.0 | Deliberate version pins; revisit when upgrading |
| DEF-8 (Q002: should acceptance-test-driven development be a sixth methodology?) | Open question to you. My view: no, the existing practices already cover it |
| DEF-9 (Q003: record this repository's own principles formally?) | Open question to you. My view: no |
| DEF-10 (#19 machine-learning skills and agent) | Parked: new scope while 114 skills wait |

## Not verified

- No model calls, installs or trial runs were made for this pass. Package costs other than evals are unknown.
- The skill listing was not observed (P10-2, P11-15).
- Eval costs come from result files on this machine only; Wave 3's $260 comes from a comment on #1450.
- Package sizes and the $50 trial cap are my judgement.
- The licence history shows when each line appeared, not what you intended.

## Appendix: where every finding went

"Rejected" and "closed" reasons are in the tables above.

| ID | Place |
|---|---|
| P00-1 | closed (fixed) |
| P00-2 | package 2 |
| P00-3 | package 2 |
| P00-4 | closed (fixed) |
| P00-5 | closed (overtaken) |
| P00-6 | package 2 |
| P09-1 | package 1 |
| P09-2 | package 1 |
| P09-3 | package 3 |
| P09-4 | package 4 |
| P09-5 | package 4 |
| P09-6 | package 1 |
| P09-7 | package 3 |
| P09-8 | package 4 |
| P09-9 | package 3 |
| P09-10 | package 1 |
| P09-11 | package 3 |
| P09-12 | package 3 |
| P09-13 | package 3 |
| P09-14 | package 2 |
| P09-15 | package 3 |
| P09-16 | package 4 |
| P09-17 | package 6 |
| P09-18 | packages 1 and 4 |
| P09-19 | package 5 |
| P09-20 | package 1 |
| P09-21 | package 1 |
| P09-22 | package 4 |
| P09-23 | package 4 |
| P09-24 | package 2 |
| P10-1 | package 7 |
| P10-2 | package 7 |
| P10-3 | package 2 |
| P10-4 | package 2 |
| P10-5 | package 2 |
| P10-6 | package 2 |
| P10-7 | package 2 |
| P10-8 | package 2 |
| P10-9 | package 2 |
| P10-10 | package 7 |
| P10-11 | rejected for now |
| P10-12 | rejected for now |
| P10-13 | package 2 |
| P10-14 | package 2 |
| P10-15 | package 2 |
| P11-1 | package 6 (decision D1) |
| P11-2 | package 1 |
| P11-3 | package 6 |
| P11-4 | package 6 |
| P11-5 | package 6 |
| P11-6 | package 6 |
| P11-7 | package 1 |
| P11-8 | package 1 |
| P11-9 | package 6 |
| P11-10 | package 6 |
| P11-11 | rejected for now |
| P11-12 | package 6 |
| P11-13 | package 1 |
| P11-14 | package 1 |
| P11-15 | package 7 |
| P11-16 | package 6 |
| P11-17 | package 6 |
| P11-18 | package 2 |
| P11-19 | package 1 |
| S12-1 | package 5 |
| S12-2 | packages 5 and 7 |
| AP-1 (skills no agent or command mentions) | package 7 |
| AP-2 (data-engineer loads no test skill) | package 4 |
| AP-3 (open questions not recorded, 01b) | package 5 |
| DEF-1 (circuit breaker, bulkhead, retry in build skills) | package 7 |
| DEF-2 (front-end performance, load, chaos testing) | package 7 |
| DEF-3 (pipeline jobs, make targets, platform-engineer duties) | package 7 |
| DEF-4 (Python build-skill leftovers, #1477) | package 7 |
| DEF-5 (end-to-end ports reaching Helm values) | package 7 |
| DEF-6 | left out |
| DEF-7 | left out |
| DEF-8 | left out (open question) |
| DEF-9 | left out (open question) |
| DEF-10 | left out (parked) |
| DEF-11 (#1553) | package 3 |
| DEF-12 (#1208) | package 4 |

IDs beginning `S12-`, `AP-` and `DEF-` were assigned in this pass to items that had none.
