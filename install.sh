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
	warn "iTerm2 not found in /Applications. Install it from https://iterm2.com first."
	exit 1
fi

# --- 1. install the per-pane helper ----------------------------------------
info "Installing helper scripts into $BIN_DIR"
mkdir -p "$BIN_DIR"
cp "$REPO_DIR/bin/short-pane" "$BIN_DIR/short-pane"
chmod +x "$BIN_DIR/short-pane"
ok "short-pane"

# --- 2. read your real Default profile colors (so the shell pane matches) ---
info "Reading your iTerm2 Default profile colors"
COLORS="$(osascript <<'EOF' 2>/dev/null || true
tell application "iTerm2"
	set w to (create window with default profile command "sleep 1")
	delay 0.6
	set s to current session of w
	set bg to background color of s
	set fg to foreground color of s
	set cc to cursor color of s
	close w
	return ((item 1 of bg) & "," & (item 2 of bg) & "," & (item 3 of bg) & "|" & ¬
		(item 1 of fg) & "," & (item 2 of fg) & "," & (item 3 of fg) & "|" & ¬
		(item 1 of cc) & "," & (item 2 of cc) & "," & (item 3 of cc))
end tell
EOF
)"

if [[ -n "$COLORS" && "$COLORS" == *"|"* ]]; then
	SHELL_BG="${COLORS%%|*}"
	rest="${COLORS#*|}"
	SHELL_FG="${rest%%|*}"
	SHELL_CURSOR="${rest##*|}"
	ok "Default colors detected (bg=$SHELL_BG)"
else
	warn "Could not read Default colors; falling back to a dark navy."
	SHELL_BG="4273, 5020, 6015"
	SHELL_FG="54360, 54362, 54361"
	SHELL_CURSOR="65533, 65535, 65533"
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
if osacompile -o /tmp/short-check.scptd "$BIN_DIR/short.scpt" >/dev/null 2>&1; then
	rm -rf /tmp/short-check.scptd
	ok "short.scpt"
else
	warn "short.scpt failed to compile — check iTerm2 is installed."
fi

# --- 4. install the light "Claude" iTerm2 profile --------------------------
info "Installing the light \"Claude\" iTerm2 profile"
mkdir -p "$PROFILES_DIR"
cp "$REPO_DIR/iterm/Claude.json" "$PROFILES_DIR/claude-short.json"
ok "Dynamic profile (iTerm picks it up automatically)"

# --- 5. add the `short` function to ~/.zshrc -------------------------------
info "Adding the short() function to ~/.zshrc"
if grep -qF "$MARKER_START" "$ZSHRC" 2>/dev/null; then
	# Replace the existing block so re-runs stay clean.
	tmp="$(mktemp)"
	awk -v s="$MARKER_START" -v e="$MARKER_END" '
		$0==s {skip=1} !skip {print} $0==e {skip=0}' "$ZSHRC" > "$tmp"
	mv "$tmp" "$ZSHRC"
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
