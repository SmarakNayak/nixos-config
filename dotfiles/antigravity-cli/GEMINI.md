# Global Rules

## Terminal Sandbox
- For git commands that write `.git` or access the network (`git add`, `git commit`, `git push`, `git pull`, `git fetch`), use `BypassSandbox: true` on the first attempt instead of trying sandboxed first.
