# PR #2081 Windows job failures

PR #2081 (branch `fix/preface-title-block`). Four Windows jobs failed on
2026-12-17.

Not checked yet, because the logs could not be read from the lane sandbox
(`gh`, `curl` to api.github.com and web fetches are all refused there):

- whether #2081 is merged;
- whether the same jobs passed on ubuntu and macOS for Ruby 3.4 and 4.0;
- the failing step and first error line of each job.

Run the command in the last column to fill in "Failed on". Check the two
points above while doing it, then delete this note.

| Job | Run ID | Job ID | URL | Failed on | Command to fill it |
|-----|--------|--------|-----|-----------|--------------------|
| CSS packaging on Ruby 3.4 windows-latest | 50056806037 | 154317039765 | https://github.com/metanorma/metanorma-iso/actions/runs/50056806037/job/154317039765 | log not read yet | `gh run view 50056806037 --log-failed --job 154317039765` |
| CSS packaging on Ruby 4.0 windows-latest | 50056806037 | 154317039985 | https://github.com/metanorma/metanorma-iso/actions/runs/50056806037/job/154317039985 | log not read yet | `gh run view 50056806037 --log-failed --job 154317039985` |
| rake / Test on Ruby 3.4 windows-latest | 50056807021 | 154317170217 | https://github.com/metanorma/metanorma-iso/actions/runs/50056807021/job/154317170217 | log not read yet | `gh run view 50056807021 --log-failed --job 154317170217` |
| rake / Test on Ruby 4.0 windows-latest | 50056807021 | 154317170316 | https://github.com/metanorma/metanorma-iso/actions/runs/50056807021/job/154317170316 | log not read yet | `gh run view 50056807021 --log-failed --job 154317170316` |

Alternative to `gh run view`:
`gh api repos/metanorma/metanorma-iso/actions/jobs/<job id>/logs`.
