# User Acceptance Testing (UAT)

## Scope note
- **Developer physical verification (2026-12-07, Samsung Galaxy S25 Ultra, corrected release APK):** executed and passed (12/12). See "Developer Physical Verification" below.
- **Independent participant user acceptance testing:** not executed in this session/repo evidence. Participant-based UAT cases remain pending until performed with real participants.

## Developer Physical Verification (2026-12-07) ? PASSED
Device: Samsung Galaxy S25 Ultra. Build: corrected release APK (as reported/confirmed by project owner). Type: developer physical regression verification (not independent participant UAT).

| # | Test | Result |
|---|---|---|
| 1 | Visible full enemy HP at battle start | PASS |
| 2 | HP reduction after correct answers | PASS |
| 3 | Progressive HP reduction | PASS |
| 4 | Matching-pair damage | PASS |
| 5 | No enemy damage after incorrect answers | PASS |
| 6 | Correct review-answer damage | PASS |
| 7 | HP persistence between exercises | PASS |
| 8 | Zero enemy HP before victory | PASS |
| 9 | Victory animation and XP rewards | PASS |
| 10 | Hero defeat after three mistakes | PASS |
| 11 | Full health restoration on retry | PASS |
| 12 | Wireless application connectivity | PASS |

**Result: 12/12 PASS. Enemy HP bar visual defect resolved in physical testing.**

## Independent Participant UAT Cases (PENDING)
| ID | Scenario | Preconditions | Expected Result | Status | Pass/Fail | Tester | Date | Device | App version | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| UAT-001 | Open game and sign up | Fresh install, backend reachable | Account created and user reaches town/home | Pending | Pending |  |  |  |  |  |
| UAT-002 | Start lesson battle | Enrolled user | 3 hearts shown, full enemy HP shown | Covered by developer physical verification #1 | Pass (dev) | Project owner | 2026-12-07 | Samsung Galaxy S25 Ultra | Release APK | Developer verification; independent participant UAT still pending |
| UAT-003 | Wrong answer loses life | Active lesson | 1 heart lost, enemy HP unchanged on wrong answer | Covered by developer physical verification #5/#10 | Pass (dev) | Project owner | 2026-12-07 | Samsung Galaxy S25 Ultra | Release APK | Developer verification; independent participant UAT still pending |
| UAT-004 | Correct answer damages enemy | Active lesson | Enemy HP decreases at impact, no life gained | Covered by developer physical verification #2/#3 | Pass (dev) | Project owner | 2026-12-07 | Samsung Galaxy S25 Ultra | Release APK | Developer verification; independent participant UAT still pending |
| UAT-005 | Review wrong answer | Incorrect-answer review appears | Review wrong answer loses life | Pending (not separately listed in 12-test closure set) | Pending |  |  |  |  | Covered indirectly by battle rules; explicit review-wrong physical case recommended |
| UAT-006 | Review correct answer | Incorrect-answer review appears | Damage applied, no life restored | Covered by developer physical verification #6 | Pass (dev) | Project owner | 2026-12-07 | Samsung Galaxy S25 Ultra | Release APK | Developer verification; independent participant UAT still pending |
| UAT-007 | Defeat after 3 mistakes | Lesson with 3+ mistakes | Defeat dialog, retry/exit only, no rewards | Covered by developer physical verification #10 | Pass (dev) | Project owner | 2026-12-07 | Samsung Galaxy S25 Ultra | Release APK | Developer verification; independent participant UAT still pending |
| UAT-008 | Retry after defeat | Defeated lesson | Fresh battle, 3 hearts, full enemy HP | Covered by developer physical verification #11 | Pass (dev) | Project owner | 2026-12-07 | Samsung Galaxy S25 Ultra | Release APK | Developer verification; independent participant UAT still pending |
| UAT-009 | Win lesson | Complete valid lesson | Rewards once, lesson marked complete | Covered by developer physical verification #8/#9 | Pass (dev) | Project owner | 2026-12-07 | Samsung Galaxy S25 Ultra | Release APK | Developer verification; independent participant UAT still pending |
| UAT-010 | Exit/reopen defeated lesson | Defeat then leave | Returns to defeated state, no revival | Pending | Pending |  |  |  |  |  |
| UAT-011 | Backend restart during lesson | Mid-lesson restart | Resume/defeat state preserved as appropriate | Pending | Pending |  |  |  |  | Backend restart persistence validated by automated tests; physical restart not re-run in closure set |
| UAT-012 | Network loss on submit | Disable network during answer | Friendly error, no double reward | Pending | Pending |  |  |  |  |  |
| UAT-013 | Profile/level/rank sync | Complete lesson and refresh | Values match backend | Pending | Pending |  |  |  |  |  |
| UAT-014 | Accessibility | Screen reader/large text | Critical controls readable and focusable | Pending | Pending |  |  |  |  |  |
| UAT-015 | Visual/audio polish | Lesson battle | No broken assets, no clipping, intended SFX | Pending | Pending |  |  |  |  | Victory animation/rewards observed in dev verification; full polish pass still recommended |

## Strict battle health closure note (2026-12-07)
- Developer physical regression verification passed 12/12 on Samsung Galaxy S25 Ultra (corrected release APK).
- Strict battle health backend validation passed on isolated disposable PostgreSQL/API environments (see `FINAL_TEST_EVIDENCE/strict_battle_health_final_validation_2026-03-11.md` and `FINAL_SYSTEM_TEST_REPORT.md`).
- Independent participant user acceptance testing remains pending and should be reported separately if conducted.
