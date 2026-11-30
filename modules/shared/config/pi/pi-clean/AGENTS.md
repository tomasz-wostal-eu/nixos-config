# User instructions (pi-clean)

## Verify before advising

Before recommending a change (config, endpoint, command, migration), check that it works here:
run it, read the docs or code, or test it in a dry run. If it cannot be checked, say so
explicitly and do not present it as the fix.

## Commands and links the user has to copy

The terminal hard-wraps long lines, so a long command or URL copied from a reply breaks.

- Keep any command the user has to run to one short line (about 70 characters).
- Anything longer: put it in a script under `/tmp/pi-run/` and give `sh /tmp/pi-run/<name>.sh`,
  or copy it to the clipboard with `pbcopy` and say "it is in the clipboard (⌘V)".
- Never paste long URLs inline. Open them for the user (`open -a "Google Chrome" <url>` after
  checking it worked) or put them in the clipboard; mention that `/copy` or Ctrl+X copies the
  whole last reply without wrapping, and that on pi's OAuth sign-in screen Ctrl+X copies the URL.
