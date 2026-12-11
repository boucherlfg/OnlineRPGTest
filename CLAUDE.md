# CLAUDE.md

## Workflow rules

- Work only on the `main` branch. Do not create or push other branches.
- Whenever a workflow (CI/GitHub Actions run) is triggered by a push, poll its status until it finishes, then tell the user the result (success or failure).
