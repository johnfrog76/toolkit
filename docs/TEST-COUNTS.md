# Test counts

The counts a full run printed, as of version **1.12.0**: the CLI per suite and in total, the
agent's `pytest` and the web UI's `npm test`. `Scripts/Write-TestCounts.ps1` writes this page in the
release pull request, from a full `tkTest` run, and it changes only with the version: between
releases `main` moves on and these figures stay where the last release left them. No other document
states them. [Testing](TESTING.md), "The counts", says how they are written.

```text
Consts 365, Compat 2003, Menu 2271, Environment 183, Archive 360, PRComments 795, BackfillStamps 50, Changelog 100, Update 68, Start 88, PullRequest 30, CloseWorkItem 57, PromptStatus 130, ThreadHash 86, Setup 120, Move 54, Billable 46, Plan 206, Tag 42, Backlog 323, MyWork 292, Cover 106, Design 907, NewPrompt 216, ExitCodes 480, Autoload 88, GitRoot 17, Sync 160, Connect 62, NewSpace 151, HowWeWork 42, EditItem 95, Land 162, Burn 198, PublishPR 48, Config 825, HubJson 186, Portability 372, Web 207, Agent 144, TestAll 453, ModuleCommands 96, Reminders 143, Rituals 1608, StandupRemind 88, Triage 353, StartWork 114, OrgChart 902, Releases 891, HubLinks 391, Review 111, WorkReview 53, SendTeams 66, NewMeeting 63, MeetingAgenda 179, DocCounts 212
56 suites, 17858 assertions
pytest: 2173 passed, 7 skipped
web: 299 suites, 4477 tests
```
