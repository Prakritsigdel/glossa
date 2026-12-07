# User Acceptance Testing (Manual - Pending)

## Status
No physical-device or real-user testing was executed in this session. All cases below are PENDING.

| ID | Scenario | Preconditions | Expected behavior | Actual | Status | Device | Tester | Date | Screenshot | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| UAT-001 | Fresh install + register/login | APK installed, backend reachable | Register/login works; no misleading Google/reset controls | Pending | Pending |  |  |  |  |  |
| UAT-002 | Start lesson battle | Enrolled user | 3 hearts shown, full enemy HP shown | Pending | Pending |  |  |  |  |  |
| UAT-003 | Wrong answer loses life | Active lesson | 1 heart lost, enemy HP unchanged on wrong answer | Pending | Pending |  |  |  |  |  |
| UAT-004 | Correct answer damages enemy | Active lesson | Enemy HP decreases at impact, no life gained | Pending | Pending |  |  |  |  |  |
| UAT-005 | Third wrong answer defeat | 2 lives left | Battle Defeated result: 0/3 lives, 0 XP, mistake info, Retry Lesson/Return to Town | Pending | Pending |  |  |  |  |  |
| UAT-006 | Defeat restart persistence | Defeated run | Reopening app does not revive defeated run | Pending | Pending |  |  |  |  |  |
| UAT-007 | Retry after defeat | Defeat result screen | Fresh run starts with 3 lives/full HP | Pending | Pending |  |  |  |  |  |
| UAT-008 | Return to town after defeat | Defeat result screen | Returns to town, no rewards | Pending | Pending |  |  |  |  |  |
| UAT-009 | Matching wrong pair | MatchWords exercise | Wrong pair costs life; can retry matching flow per rules | Pending | Pending |  |  |  |  |  |
| UAT-010 | Network interruption retry | During answer submit | No double life/HP mutation after retry | Pending | Pending |  |  |  |  |  |

## Real-user evaluation questionnaire (not administered)
- Was navigation clear? (1-5)
- Was battle health/lives understandable? (1-5)
- Was defeat feedback clear? (1-5)
- Did the app feel responsive? (1-5)
- Any confusion/errors observed? (free text)
No participant responses collected.

## Strict battle health closure note (2026-03-11)
- Prior 19/19 physical-device results remain earlier-installed-version evidence only (no new APK install this session).
- Strict battle health backend validation passed on isolated disposable PostgreSQL/API environments (see FINAL_TEST_EVIDENCE/strict_battle_health_final_validation_2026-03-11.md). Physical defeat/retry UI still requires controlled device install after deploy.
