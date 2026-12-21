# PR #2081 Windows job failures

PR #2081 (branch `fix/preface-title-block`) was merged on 2026-12-17. Four
Windows jobs on it ended in FAILURE (checked by the lead with
`gh pr view 2081`, statusCheckRollup).

The failing step and first error line of each job are not recorded yet. The
job logs need a GitHub token, and the lane that wrote this note had none. A
follow-up card ("Fill the four 'Failed on' rows from the #2081 Windows job
logs") covers reading them. Not checked either: whether the same jobs passed
on ubuntu and macOS.

To fill a row, open the job link, or run the command in the last column, and
replace "Not read" with the failing step and its first error line.

| Job | Run ID | Job ID | Job log | Failed on | Command to fill it |
|-----|--------|--------|---------|-----------|--------------------|
| rake / Test on Ruby 3.4 windows-latest | 50056807021 | 154317170217 | https://github.com/metanorma/metanorma-iso/actions/runs/50056807021/job/154317170217 | Not read: the job log needs a GitHub token. See left_out. | `gh run view 50056807021 --repo metanorma/metanorma-iso --log-failed --job 154317170217` |
| rake / Test on Ruby 4.0 windows-latest | 50056807021 | 154317170316 | https://github.com/metanorma/metanorma-iso/actions/runs/50056807021/job/154317170316 | Not read: the job log needs a GitHub token. See left_out. | `gh run view 50056807021 --repo metanorma/metanorma-iso --log-failed --job 154317170316` |
| CSS packaging on Ruby 3.4 windows-latest | 50056806037 | 154317039765 | https://github.com/metanorma/metanorma-iso/actions/runs/50056806037/job/154317039765 | Not read: the job log needs a GitHub token. See left_out. | `gh run view 50056806037 --repo metanorma/metanorma-iso --log-failed --job 154317039765` |
| CSS packaging on Ruby 4.0 windows-latest | 50056806037 | 154317039985 | https://github.com/metanorma/metanorma-iso/actions/runs/50056806037/job/154317039985 | Not read: the job log needs a GitHub token. See left_out. | `gh run view 50056806037 --repo metanorma/metanorma-iso --log-failed --job 154317039985` |

Alternative to `gh run view`:
`gh api repos/metanorma/metanorma-iso/actions/jobs/<job id>/logs`.
