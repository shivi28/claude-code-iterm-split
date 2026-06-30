# `short` — open a split iTerm2 window with a shell on one side and Claude Code
# on the other, both in the current directory.
#
#   short        side-by-side: shell 30% (left)  | Claude 70% (right)
#   short --h    stacked:      shell 30% (top)   | Claude 70% (bottom)
#
# The directory is base64-encoded so paths with spaces survive iTerm's argument
# parsing. Installed by install.sh (which appends this to ~/.zshrc).
short() {
	local orient=v
	[[ "$1" == "--h" || "$1" == "-h" || "$1" == "--horizontal" ]] && orient=h
	osascript "$HOME/bin/short.scpt" "$(printf %s "$PWD" | base64 | tr -d '\n')" "$orient"
}
