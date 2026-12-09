#!/bin/bash
# Glass Dock: the workspace overview's "smart" side. Asks Claude (the fast
# model, through the Claude Code CLI the user is logged into) about the
# windows on each workspace. Only runs when the user turned the option on.
#   $1  areas      $2  language of the answers (pt, en…)
#   stdin: JSON (see DockSmart.qml, at most 32 KiB)
#   stdout: the model's JSON answer (cut past 64 KiB)
# Exit 3: no claude command. The window titles go to Anthropic, nowhere else;
# no tools, no session saved, none of the user's hooks or project files.
command -v claude >/dev/null 2>&1 || exit 3
lang="${2:-en}"
case "$1" in
  areas) system="You label virtual desktops (workspaces) from the windows open on them. Input JSON: {palette:[colour names], areas:[{id, name (given by the user, may be empty), minutes (time spent there today), windows:[{a, app, title}]}]}. For every area return: name = what the person is working on there (project or subject, at most 3 words, no quotes, no trailing dot, written in language '$lang'; never just an app name when the titles say more); summary = one line, at most 10 words, language '$lang', saying what is going on there; color = index into palette that suits the subject, different areas get different indexes. Then moves: windows that obviously belong to another area's subject, as {a, to (that area's id), why (at most 8 words, language '$lang')}; be conservative, an empty list is the normal answer. Then labels: for every window, a short clear label of what it is (at most 4 words, language '$lang', no app name unless the title says nothing else), as {\"<a>\": \"label\"}. Last, for every area, related: the a of windows on OTHER areas that are about this area's subject (at most 3, an empty list is normal). Reply with JSON only, no code fence: {\"areas\":{\"<id>\":{\"name\":\"\",\"summary\":\"\",\"color\":0,\"related\":[]}},\"moves\":[],\"labels\":{}}" ;;
  organize) system="You tidy virtual desktops (workspaces): group the windows by subject. Input JSON: {areas:[{id, name, windows:[{a, app, title}]}]}. Propose the smallest set of moves that leaves each area about one subject: every window that would sit better elsewhere, as {a, to, why}; to = the id of an existing area, or 0 for one new empty area (all windows sent to 0 go to the same new area, so use it for a single subject that has no area yet); why = at most 8 words, language '$lang'. Leave windows that are fine where they are out. Reply with JSON only, no code fence: {\"moves\":[]}" ;;
  *) exit 2 ;;
esac
cd "${XDG_RUNTIME_DIR:-/tmp}" || exit 1
# Bounded both ways: at most 32 KiB in (the dock already trims it), at most
# 64 KiB + 1 out (the dock drops an answer that long), 90 s in all.
head -c 32768 | timeout 90 claude -p --model haiku --tools "" --no-session-persistence --disable-slash-commands \
  --strict-mcp-config --setting-sources project --system-prompt "$system" 2>/dev/null | head -c 65537
