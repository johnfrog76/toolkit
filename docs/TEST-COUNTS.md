# Test counts

The counts a full run printed, as of version **1.11.0**: the CLI per suite and in total, the
agent's `pytest` and the web UI's `npm test`. `Scripts/Write-TestCounts.ps1` writes this page in the
release pull request, from a full `tkTest` run, and it changes only with the version: between
releases `main` moves on and these figures stay where the last release left them. No other document
states them. [Testing](TESTING.md), "The counts", says how they are written.

```text
Consts 305, Compat 2003, Menu 2274, Environment 159, Archive 217, PRComments 699, BackfillStamps 50, Changelog 100, Update 68, Start 88, PullRequest 14, CloseWorkItem 53, PromptStatus 125, ThreadHash 86, Setup 82, Move 51, Billable 46, Plan 176, Tag 34, Backlog 103, MyWork 292, Cover 106, Design 303, NewPrompt 159, ExitCodes 153, Autoload 89, GitRoot 17, Sync 86, Connect 62, NewSpace 149, HowWeWork 42, EditItem 69, Land 148, Burn 198, PublishPR 39, Config 424, HubJson 186, Portability 337, Web 203, Agent 129, TestAll 404, ModuleCommands 88, Reminders 71, Rituals 1538, StandupRemind 85, Triage 325, StartWork 94, OrgChart 882, Releases 287, HubLinks 299, Review 82, WorkReview 36, SendTeams 56, NewMeeting 63, MeetingAgenda 178, DocCounts 205
56 suites, 14617 assertions
pytest: 1961 passed, 6 skipped
web: 289 suites, 4212 tests
```
