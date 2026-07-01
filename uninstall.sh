#!/bin/zsh
# Uninstaller for the `short` Claude Code + iTerm2 split layout.
set -e

BIN_DIR="$HOME/bin"
PROFILES_DIR="$HOME/Library/Application Support/iTerm2/DynamicProfiles"
ZSHRC="$HOME/.zshrc"
MARKER_START="# >>> claude-code-iterm-split (short) >>>"
MARKER_END="# <<< claude-code-iterm-split (short) <<<"

info() { print -P "%F{cyan}==>%f $*"; }

info "Removing helper scripts"
rm -f "$BIN_DIR/short.scpt" "$BIN_DIR/short-pane"

info "Removing the Claude iTerm2 profile"
rm -f "$PROFILES_DIR/claude-short.json"

info "Removing the short() block from ~/.zshrc"
if grep -qF "$MARKER_START" "$ZSHRC" 2>/dev/null; then
	# `cat >` rather than `mv` so a symlinked ~/.zshrc is preserved.
	tmp="$(mktemp)"
	awk -v s="$MARKER_START" -v e="$MARKER_END" '
		$0==s {skip=1} !skip {print} $0==e {skip=0}' "$ZSHRC" > "$tmp"
	cat "$tmp" > "$ZSHRC"
	rm -f "$tmp"
fi

print -P "%F{green}Done.%f Run  source ~/.zshrc  (and reopen iTerm2) to finish."
