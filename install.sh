#!/bin/zsh
# Installer for the `short` Claude Code + iTerm2 split layout.
# Safe to re-run (idempotent). See README.md for details.
set -e

REPO_DIR="${0:A:h}"          # directory this script lives in
BIN_DIR="$HOME/bin"
PROFILES_DIR="$HOME/Library/Application Support/iTerm2/DynamicProfiles"
ZSHRC="$HOME/.zshrc"
MARKER_START="# >>> claude-code-iterm-split (short) >>>"
MARKER_END="# <<< claude-code-iterm-split (short) <<<"

info() { print -P "%F{cyan}==>%f $*"; }
warn() { print -P "%F{yellow}!! %f$*"; }
ok()   { print -P "%F{green}ok%f  $*"; }

# --- 0. sanity checks -------------------------------------------------------
[[ "$(uname)" == "Darwin" ]] || { warn "This installer is macOS-only."; exit 1; }
if [[ ! -d "/Applications/iTerm.app" && ! -d "$HOME/Applications/iTerm.app" ]]; then
	warn "iTerm2 not found. Install it from https://iterm2.com first."
	exit 1
fi
# The short() function is appended to ~/.zshrc — warn if zsh isn't the login shell.
case "${SHELL:-}" in
	*/zsh) ;;
	*) warn "Your login shell is \"${SHELL:-unknown}\", not zsh. The short() function will be appended to ~/.zshrc but won't load in other shells. Switch with:  chsh -s /bin/zsh" ;;
esac

# --- 1. install the per-pane helper ----------------------------------------
info "Installing helper scripts into $BIN_DIR"
mkdir -p "$BIN_DIR"
cp "$REPO_DIR/bin/short-pane" "$BIN_DIR/short-pane"
chmod +x "$BIN_DIR/short-pane"
ok "short-pane"

# --- 2. read your real Default profile (name + colors) ---------------------
# Opens a tiny iTerm2 window briefly to read the live session's colors. The
# numbers are coerced to strings explicitly — `(item N of bg) & ","` in
# AppleScript would otherwise build a *list*, which osascript prints with
# garbled commas and breaks the generated script.
info "Reading your iTerm2 Default profile"
DETECTED="$(osascript <<'EOF' 2>/dev/null || true
on rgbStr(c)
	return ((item 1 of c) as string) & "," & ((item 2 of c) as string) & "," & ((item 3 of c) as string)
end rgbStr

tell application "iTerm2"
	set w to (create window with default profile command "sleep 1")
	delay 0.4
	set s to current session of w
	try
		set pname to profile name of s
	on error
		set pname to "Default"
	end try
	set bg to background color of s
	set fg to foreground color of s
	set cc to cursor color of s
	close w
	return pname & "||" & my rgbStr(bg) & "|" & my rgbStr(fg) & "|" & my rgbStr(cc)
end tell
EOF
)"

DEFAULT_PROFILE_NAME="Default"
SHELL_BG="4273, 5020, 6015"
SHELL_FG="54360, 54362, 54361"
SHELL_CURSOR="65533, 65535, 65533"

if [[ -n "$DETECTED" && "$DETECTED" == *"||"* ]]; then
	DEFAULT_PROFILE_NAME="${DETECTED%%||*}"
	rest="${DETECTED#*||}"
	SHELL_BG="${rest%%|*}"
	rest="${rest#*|}"
	SHELL_FG="${rest%%|*}"
	SHELL_CURSOR="${rest##*|}"
	ok "Default profile: \"$DEFAULT_PROFILE_NAME\" (bg=$SHELL_BG)"
else
	warn "Could not auto-detect Default profile; using dark-navy fallback colors."
	warn "(If macOS prompted for Automation permission, grant it and re-run for an exact match.)"
fi

# --- 3. generate short.scpt from the template ------------------------------
info "Generating $BIN_DIR/short.scpt"
sed \
	-e "s|@SHORT_PANE@|$BIN_DIR/short-pane|g" \
	-e "s|@SHELL_BG@|$SHELL_BG|g" \
	-e "s|@SHELL_FG@|$SHELL_FG|g" \
	-e "s|@SHELL_CURSOR@|$SHELL_CURSOR|g" \
	"$REPO_DIR/bin/short.scpt.template" > "$BIN_DIR/short.scpt"
# Validate it compiles against iTerm's dictionary.
SCPT_CHECK="$(mktemp -d)/short-check.scptd"
if osacompile -o "$SCPT_CHECK" "$BIN_DIR/short.scpt" >/dev/null 2>&1; then
	rm -rf "${SCPT_CHECK:h}"
	ok "short.scpt"
else
	rm -rf "${SCPT_CHECK:h}"
	warn "short.scpt failed to compile — check iTerm2 is installed and run osacompile manually for details."
fi

# --- 4. install the light "Claude" iTerm2 profile --------------------------
info "Installing the light \"Claude\" iTerm2 profile"
mkdir -p "$PROFILES_DIR"
DEST="$PROFILES_DIR/claude-short.json"
SRC="$REPO_DIR/iterm/Claude.json"

# Re-run safety: if the installed profile differs from the source, the user
# has customized it (per the README's "Customizing" section) — leave it alone.
if [[ -f "$DEST" ]] && ! cmp -s "$SRC" "$DEST"; then
	# But if the diff is *only* the parent-name patch, this is our own prior
	# write and is fine to refresh. Detect by comparing after patching.
	expected_after_patch="$(mktemp)"
	if [[ "$DEFAULT_PROFILE_NAME" != "Default" ]]; then
		sed "s|\"Dynamic Profile Parent Name\": \"Default\"|\"Dynamic Profile Parent Name\": \"$DEFAULT_PROFILE_NAME\"|" "$SRC" > "$expected_after_patch"
	else
		cp "$SRC" "$expected_after_patch"
	fi
	if cmp -s "$expected_after_patch" "$DEST"; then
		ok "Dynamic profile already up-to-date"
	else
		warn "Existing $DEST appears customized — leaving it alone."
		warn "(Delete it and re-run install.sh to refresh from scratch.)"
	fi
	rm -f "$expected_after_patch"
else
	cp "$SRC" "$DEST"
	if [[ "$DEFAULT_PROFILE_NAME" != "Default" ]]; then
		# Patch parent name so inheritance works when the user renamed Default.
		tmp="$(mktemp)"
		sed "s|\"Dynamic Profile Parent Name\": \"Default\"|\"Dynamic Profile Parent Name\": \"$DEFAULT_PROFILE_NAME\"|" "$DEST" > "$tmp"
		cat "$tmp" > "$DEST"
		rm -f "$tmp"
	fi
	ok "Dynamic profile installed (iTerm reads it at next launch)"
fi

# --- 5. add the `short` function to ~/.zshrc -------------------------------
info "Adding the short() function to ~/.zshrc"

# One-time backup, only on the first install (before we touch the file).
if [[ -f "$ZSHRC" && ! -f "$ZSHRC.short-backup" ]] && ! grep -qF "$MARKER_START" "$ZSHRC" 2>/dev/null; then
	cp "$ZSHRC" "$ZSHRC.short-backup"
	ok "Backed up $ZSHRC to $ZSHRC.short-backup"
fi

if grep -qF "$MARKER_START" "$ZSHRC" 2>/dev/null; then
	# Replace the existing block so re-runs stay clean. We use `cat >` rather
	# than `mv` so a symlinked ~/.zshrc (stow/chezmoi/etc.) is preserved.
	tmp="$(mktemp)"
	awk -v s="$MARKER_START" -v e="$MARKER_END" '
		$0==s {skip=1} !skip {print} $0==e {skip=0}' "$ZSHRC" > "$tmp"
	cat "$tmp" > "$ZSHRC"
	rm -f "$tmp"
fi
{
	print ""
	print "$MARKER_START"
	cat "$REPO_DIR/shell/short.zsh"
	print "$MARKER_END"
} >> "$ZSHRC"
ok "short() added to ~/.zshrc"

print ""
print -P "%F{green}Done!%f Two more steps:"
print "  1. Quit and reopen iTerm2 once (so it loads the new \"Claude\" profile)."
print "  2. Run:  source ~/.zshrc"
print ""
print "Then: cd into any project and type  short  (or  short --h  for a stacked split)."
