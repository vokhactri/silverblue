#!/usr/bin/env bash
# Run ShellCheck on every shell script in the repository.
set -euo pipefail
cd "$(dirname "$0")/../.."
# some scripts have no .sh extension, so look for a shell shebang too
{
  git ls-files -z --cached --others --exclude-standard '*.sh'
  git grep --untracked -lzE '^#!.*[/ ](ba)?sh$' -- files
} | sort -zu | xargs -0 shellcheck
